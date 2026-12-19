import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import '../tasks/data/task_store.dart';
import '../tasks/domain/models.dart';
import 'location_sheet.dart';
import 'place_finder.dart';
import 'saved_places.dart';

/// The location reminder of a task in its details.
///
/// Android and Windows pick places; elsewhere a location that came in by
/// sync is shown, and can be removed, but not picked.
class LocationRow extends StatelessWidget {
  const LocationRow({
    super.key,
    required this.store,
    required this.task,
    required this.places,
    this.saved,
  });

  final TaskStore store;
  final Task task;

  /// Null where the platform cannot pick places.
  final PlaceFinder? places;

  /// Places saved under a name: to pick from, and to name this one by.
  final SavedPlacesController? saved;

  Future<void> _pick(BuildContext context) async {
    final places = this.places;
    if (places == null) return;
    final chosen = await showLocationPicker(
      context,
      places: places,
      saved: saved,
      initial: task.location,
    );
    if (chosen != null) store.updateTask(task.id, location: chosen);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final typography = tokens.typography;
    final l10n = AppLocalizations.of(context);
    final location = task.location;
    final places = this.places;

    if (location == null) {
      if (places == null) return const SizedBox.shrink();
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: AppButton(
          label: l10n.locationAdd,
          icon: AppIcons.location,
          onPressed: () => _pick(context),
        ),
      );
    }

    final name = saved?.nameOf(location) ?? location.title;
    final label = location.trigger == LocationTrigger.leaving
        ? l10n.locationLeavingFrom(name)
        : l10n.locationArrivingAt(name);
    final hint = [
      // With a date, the place only counts from then (`placeCountsFrom`).
      if (task.dueDate != null) l10n.locationFromDue,
      if (places == null || !places.remindsHere) l10n.locationAndroidOnly,
    ].join(' · ');
    final bodyStyle = typography.body.copyWith(color: colors.textPrimary);
    return Row(
      children: [
        Icon(
          AppIcons.location,
          size: tokens.metrics.iconSize,
          color: colors.textSecondary,
        ),
        SizedBox(width: tokens.spacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (places == null)
                Text(label, style: bodyStyle)
              else
                AppPressable(
                  onPressed: () => _pick(context),
                  enlargeHitTarget: false,
                  focusRingRadius: BorderRadius.circular(tokens.radii.xs),
                  builder: (context, state) => Text(
                    label,
                    style: bodyStyle.copyWith(
                      decoration: state.hovered
                          ? TextDecoration.underline
                          : null,
                      decorationColor: colors.textSecondary,
                    ),
                  ),
                ),
              if (hint.isNotEmpty)
                Text(
                  hint,
                  style: typography.caption.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
            ],
          ),
        ),
        AppIconButton(
          icon: AppIcons.close,
          semanticLabel: l10n.locationRemove,
          onPressed: () => store.updateTask(task.id, location: null),
        ),
      ],
    );
  }
}
