import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import '../tasks/domain/models.dart';
import 'geofences.dart';

/// Lets the user pick a place for a location reminder: by search, or
/// where the phone is now. Returns the place, or null when cancelled.
Future<TaskLocation?> showLocationPicker(
  BuildContext context, {
  required GeofenceScheduler places,
  TaskLocation? initial,
}) {
  return showAppModal<TaskLocation>(
    context: context,
    dismissLabel: AppLocalizations.of(context).cancel,
    builder: (_) => _LocationSheet(places: places, initial: initial),
  );
}

class _LocationSheet extends StatefulWidget {
  const _LocationSheet({required this.places, this.initial});

  final GeofenceScheduler places;
  final TaskLocation? initial;

  @override
  State<_LocationSheet> createState() => _LocationSheetState();
}

class _LocationSheetState extends State<_LocationSheet> {
  final _query = TextEditingController();
  Timer? _debounce;
  List<TaskLocation> _results = const [];
  late TaskLocation? _chosen = widget.initial;
  late LocationTrigger _trigger =
      widget.initial?.trigger ?? LocationTrigger.arriving;
  bool _busy = false;
  bool _permitted = true;
  bool _nothingFound = false;

  /// Each search waits for a pause in typing; the geocoder is a network
  /// service with a quota.
  static const _typingPause = Duration(milliseconds: 500);

  @override
  void initState() {
    super.initState();
    widget.places.hasPermission().then((granted) {
      if (mounted) setState(() => _permitted = granted);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onQueryChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(_typingPause, () => _search(text));
  }

  Future<void> _search(String text) async {
    if (text.trim().length < 3) {
      setState(() {
        _results = const [];
        _nothingFound = false;
      });
      return;
    }
    setState(() => _busy = true);
    final results = await widget.places.search(text.trim());
    if (!mounted || text != _query.text) return;
    setState(() {
      _busy = false;
      _results = results;
      _nothingFound = results.isEmpty;
    });
  }

  Future<void> _useCurrent(AppLocalizations l10n) async {
    setState(() => _busy = true);
    final position = await widget.places.currentPosition();
    if (!mounted) return;
    if (position == null) {
      setState(() => _busy = false);
      return;
    }
    final address = await widget.places.addressAt(
      position.latitude,
      position.longitude,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _chosen = TaskLocation(
        title: address ?? l10n.locationCurrent,
        latitude: position.latitude,
        longitude: position.longitude,
      );
    });
  }

  Future<void> _requestPermission() async {
    final granted = await widget.places.requestPermission();
    if (mounted) setState(() => _permitted = granted);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final typography = tokens.typography;
    final l10n = AppLocalizations.of(context);
    final caption = typography.caption.copyWith(color: colors.textSecondary);
    final chosen = _chosen;

    return AppModalPanel(
      width: tokens.metrics.inspectorWidth,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              l10n.locationTitle,
              style: typography.headline.copyWith(color: colors.textPrimary),
            ),
          ),
          SizedBox(height: spacing.xxs),
          Text(l10n.locationIntro, style: caption),
          if (!_permitted) ...[
            SizedBox(height: spacing.sm),
            Text(
              l10n.locationPermissionNeeded,
              style: typography.caption.copyWith(color: colors.textDanger),
            ),
            SizedBox(height: spacing.xs),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton(
                label: l10n.locationAllow,
                onPressed: _requestPermission,
              ),
            ),
          ],
          SizedBox(height: spacing.md),
          AppSegmentedControl<LocationTrigger>(
            value: _trigger,
            options: {
              LocationTrigger.arriving: l10n.locationArriving,
              LocationTrigger.leaving: l10n.locationLeaving,
            },
            onChanged: (value) => setState(() => _trigger = value),
          ),
          SizedBox(height: spacing.md),
          AppTextField(
            controller: _query,
            label: l10n.locationSearch,
            placeholder: l10n.locationSearchHint,
            textInputAction: TextInputAction.search,
            onChanged: _onQueryChanged,
            onSubmitted: _search,
          ),
          SizedBox(height: spacing.xs),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppButton(
              label: l10n.locationCurrent,
              icon: AppIcons.location,
              onPressed: _busy ? null : () => _useCurrent(l10n),
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final place in _results)
                    _PlaceOption(
                      place: place,
                      selected: chosen != null && _samePlace(chosen, place),
                      onPressed: () => setState(() => _chosen = place),
                    ),
                  if (_nothingFound)
                    Padding(
                      padding: EdgeInsets.only(top: spacing.sm),
                      child: Text(l10n.locationNothingFound, style: caption),
                    ),
                ],
              ),
            ),
          ),
          if (chosen != null) ...[
            SizedBox(height: spacing.md),
            Semantics(
              liveRegion: true,
              child: Text(
                l10n.locationChosen(chosen.title),
                style: typography.body.copyWith(color: colors.textPrimary),
              ),
            ),
          ],
          SizedBox(height: spacing.lg),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: spacing.sm,
            runSpacing: spacing.sm,
            children: [
              AppButton(
                label: l10n.cancel,
                onPressed: () => Navigator.of(context).pop(),
              ),
              AppButton(
                label: l10n.locationSave,
                variant: AppButtonVariant.filled,
                onPressed: chosen == null
                    ? null
                    : () => Navigator.of(
                        context,
                      ).pop(chosen.copyWith(trigger: _trigger)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

bool _samePlace(TaskLocation a, TaskLocation b) =>
    a.latitude == b.latitude && a.longitude == b.longitude;

class _PlaceOption extends StatelessWidget {
  const _PlaceOption({
    required this.place,
    required this.selected,
    required this.onPressed,
  });

  final TaskLocation place;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    return AppPressable(
      onPressed: onPressed,
      semanticLabel: place.title,
      selected: selected,
      focusRingRadius: BorderRadius.circular(tokens.radii.sm),
      builder: (context, state) => DecoratedBox(
        decoration: BoxDecoration(
          color: selected
              ? colors.fillSelected
              : state.hovered
              ? colors.fillHover
              : colors.fillField.withValues(alpha: 0),
          borderRadius: BorderRadius.circular(tokens.radii.sm),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: tokens.spacing.sm,
            vertical: tokens.spacing.xs,
          ),
          child: Text(
            place.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: tokens.typography.body.copyWith(color: colors.textPrimary),
          ),
        ),
      ),
    );
  }
}
