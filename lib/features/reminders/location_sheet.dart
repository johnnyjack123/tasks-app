import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import '../tasks/domain/models.dart';
import 'place_finder.dart';
import 'saved_places.dart';

/// Lets the user pick a place for a location reminder: one saved under a
/// name, by search, or where the phone is now; a place found can be saved
/// under a name on the way. Returns the place, or null when cancelled.
Future<TaskLocation?> showLocationPicker(
  BuildContext context, {
  required PlaceFinder places,
  SavedPlacesController? saved,
  TaskLocation? initial,
}) {
  return showAppModal<TaskLocation>(
    context: context,
    dismissLabel: AppLocalizations.of(context).cancel,
    builder: (_) =>
        _LocationSheet(places: places, saved: saved, initial: initial),
  );
}

/// Lets the user find a place, by search or where the device is now, and
/// save it to [saved] under a name, without a task: from the settings.
/// Returns the place saved, or null when cancelled.
Future<SavedPlace?> showPlaceSaver(
  BuildContext context, {
  required PlaceFinder places,
  required SavedPlacesController saved,
}) async {
  final location = await showAppModal<TaskLocation>(
    context: context,
    dismissLabel: AppLocalizations.of(context).cancel,
    builder: (_) =>
        _LocationSheet(places: places, saved: saved, onlySaving: true),
  );
  return location == null ? null : saved.placeOf(location);
}

class _LocationSheet extends StatefulWidget {
  const _LocationSheet({
    required this.places,
    this.saved,
    this.initial,
    this.onlySaving = false,
  });

  final PlaceFinder places;
  final SavedPlacesController? saved;
  final TaskLocation? initial;

  /// For a place to save, not one for a task: no trigger, no saved places
  /// to pick, and the name is asked for at once.
  final bool onlySaving;

  @override
  State<_LocationSheet> createState() => _LocationSheetState();
}

class _LocationSheetState extends State<_LocationSheet> {
  final _query = TextEditingController();
  final _name = TextEditingController();
  Timer? _debounce;
  List<TaskLocation> _results = const [];
  late TaskLocation? _chosen = widget.initial;
  late LocationTrigger _trigger =
      widget.initial?.trigger ?? LocationTrigger.arriving;
  bool _busy = false;
  bool _permitted = true;
  bool _nothingFound = false;

  /// Whether the field for a name to save the chosen place under shows.
  bool _naming = false;

  /// Each search waits for a pause in typing; the geocoder is a network
  /// service with a quota.
  static const _typingPause = Duration(milliseconds: 500);

  @override
  void initState() {
    super.initState();
    unawaited(
      widget.places.hasPermission().then((granted) {
        if (mounted) setState(() => _permitted = granted);
      }),
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    _name.dispose();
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

  void _choose(TaskLocation place) => setState(() {
    _chosen = place;
    _naming = false;
  });

  /// Saves the chosen place under the name typed, and the task takes that
  /// name, so it shows it on other devices too.
  void _saveChosen() {
    final place = _placeToSave();
    if (place == null) return;
    widget.saved?.save(place);
    setState(() {
      _chosen = place.toLocation();
      _naming = false;
      _name.clear();
    });
  }

  SavedPlace? _placeToSave() {
    final chosen = _chosen;
    final name = _name.text.trim();
    if (chosen == null || name.isEmpty) return null;
    return SavedPlace(
      name: name,
      latitude: chosen.latitude,
      longitude: chosen.longitude,
      address: chosen.title == name ? '' : chosen.title,
    );
  }

  /// [_LocationSheet.onlySaving]: saves and closes.
  void _saveAndClose() {
    final place = _placeToSave();
    if (place == null) return;
    widget.saved?.save(place);
    Navigator.of(context).pop(place.toLocation());
  }

  /// The place picked; the one the task had, unchanged, keeps whether it
  /// reminded already.
  TaskLocation _result(TaskLocation chosen) {
    final picked = chosen.copyWith(trigger: _trigger);
    final initial = widget.initial;
    return initial != null &&
            initial.title == picked.title &&
            initial.samePlaceAs(picked)
        ? initial
        : picked;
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
    final saved = widget.saved;
    final savedPlaces = saved?.places ?? const <SavedPlace>[];
    final chosenSaved = chosen == null ? null : saved?.placeOf(chosen);
    final search = widget.places.canSearch;
    final onlySaving = widget.onlySaving;
    final nameField = AppTextField(
      controller: _name,
      label: l10n.placeName,
      placeholder: l10n.placeNameHint,
      autofocus: !onlySaving,
      textInputAction: TextInputAction.done,
      // The save button below waits for a name.
      onChanged: onlySaving ? (_) => setState(() {}) : null,
      onSubmitted: (_) => onlySaving ? _saveAndClose() : _saveChosen(),
    );

    return AppModalPanel(
      width: tokens.metrics.inspectorWidth,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              onlySaving ? l10n.placeNew : l10n.locationTitle,
              style: typography.headline.copyWith(color: colors.textPrimary),
            ),
          ),
          if (!onlySaving) ...[
            SizedBox(height: spacing.xxs),
            Text(
              search
                  ? l10n.locationIntro
                  : widget.places.remindsHere
                  ? l10n.locationIntroPc
                  : l10n.locationIntroPcOff,
              style: caption,
            ),
          ],
          if (!_permitted) ...[
            SizedBox(height: spacing.sm),
            Text(
              search
                  ? l10n.locationPermissionNeeded
                  : l10n.locationPermissionPc,
              style: typography.caption.copyWith(color: colors.textDanger),
            ),
            SizedBox(height: spacing.xs),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton(
                label: search ? l10n.locationAllow : l10n.locationOpenSettings,
                onPressed: _requestPermission,
              ),
            ),
          ],
          SizedBox(height: spacing.md),
          if (!onlySaving) ...[
            AppSegmentedControl<LocationTrigger>(
              value: _trigger,
              options: {
                LocationTrigger.arriving: l10n.locationArriving,
                LocationTrigger.leaving: l10n.locationLeaving,
              },
              onChanged: (value) => setState(() => _trigger = value),
            ),
            SizedBox(height: spacing.md),
          ],
          if (search) ...[
            AppTextField(
              controller: _query,
              label: l10n.locationSearch,
              placeholder: l10n.locationSearchHint,
              textInputAction: TextInputAction.search,
              onChanged: _onQueryChanged,
              onSubmitted: _search,
            ),
            SizedBox(height: spacing.xs),
          ],
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppButton(
              label: l10n.locationCurrent,
              icon: AppIcons.location,
              onPressed: _busy ? null : () => _useCurrent(l10n),
            ),
          ),
          // Saved places and results scroll together, so however many
          // there are, the sheet fits above a phone's keyboard.
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (savedPlaces.isNotEmpty && !onlySaving) ...[
                    SizedBox(height: spacing.sm),
                    Text(l10n.placesSaved, style: caption),
                    SizedBox(height: spacing.xxs),
                    for (final place in savedPlaces)
                      _PlaceOption(
                        title: place.name,
                        subtitle: place.address,
                        selected: chosenSaved == place,
                        onPressed: () => _choose(place.toLocation()),
                      ),
                    if (_results.isNotEmpty) SizedBox(height: spacing.sm),
                  ],
                  for (final place in _results)
                    _PlaceOption(
                      title: place.title,
                      selected: chosen != null && _samePlace(chosen, place),
                      onPressed: () => _choose(place),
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
                l10n.locationChosen(chosenSaved?.name ?? chosen.title),
                style: typography.body.copyWith(color: colors.textPrimary),
              ),
            ),
            if (onlySaving) ...[
              SizedBox(height: spacing.xs),
              nameField,
            ] else if (saved != null && chosenSaved == null) ...[
              SizedBox(height: spacing.xs),
              if (_naming)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(child: nameField),
                    SizedBox(width: spacing.sm),
                    AppButton(label: l10n.placeSave, onPressed: _saveChosen),
                  ],
                )
              else
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: AppButton(
                    label: l10n.placeSaveAs,
                    icon: AppIcons.starFill,
                    onPressed: () => setState(() => _naming = true),
                  ),
                ),
            ],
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
              if (onlySaving)
                AppButton(
                  label: l10n.placeSave,
                  variant: AppButtonVariant.filled,
                  onPressed: _placeToSave() == null ? null : _saveAndClose,
                )
              else
                AppButton(
                  label: l10n.locationSave,
                  variant: AppButtonVariant.filled,
                  onPressed: chosen == null
                      ? null
                      : () => Navigator.of(context).pop(_result(chosen)),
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
    required this.title,
    this.subtitle = '',
    required this.selected,
    required this.onPressed,
  });

  final String title;

  /// Shown beneath the title, e.g. a saved place's address.
  final String subtitle;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    return AppPressable(
      onPressed: onPressed,
      semanticLabel: title,
      selected: selected,
      focusRingRadius: BorderRadius.circular(tokens.radii.sm),
      // Full width: on touch screens the pressable centres what is
      // narrower, to enlarge its target.
      builder: (context, state) => Container(
        width: double.infinity,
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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: tokens.typography.body.copyWith(
                  color: colors.textPrimary,
                ),
              ),
              if (subtitle.isNotEmpty)
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.typography.caption.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
