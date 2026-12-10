import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import '../tasks/data/task_store.dart';
import '../tasks/domain/models.dart';
import 'geofences.dart';
import 'location_sheet.dart';

/// The location reminder of a task in its details.
///
/// Only Android watches places; elsewhere a location that came in by sync
/// is shown, and can be removed, but not picked.
class LocationRow extends StatelessWidget {
  const LocationRow({
    super.key,
    required this.store,
    required this.task,
    required this.places,
  });

  final TaskStore store;
  final Task task;

  /// Null where the platform cannot watch places.
  final GeofenceScheduler? places;

  Future<void> _pick(BuildContext context) async {
    final places = this.places;
    if (places == null) return;
    final chosen = await showLocationPicker(
      context,
      places: places,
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

    final label = location.trigger == LocationTrigger.leaving
        ? l10n.locationLeavingFrom(location.title)
        : l10n.locationArrivingAt(location.title);
    return Row(
      children: [
        Icon(
          AppIcons.location,
          size: tokens.metrics.iconSize,
          color: colors.textSecondary,
        ),
        SizedBox(width: tokens.spacing.sm),
        Expanded(
          child: places == null
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: typography.body.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                    Text(
                      l10n.locationAndroidOnly,
                      style: typography.caption.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                )
              : AppPressable(
                  onPressed: () => _pick(context),
                  enlargeHitTarget: false,
                  focusRingRadius: BorderRadius.circular(tokens.radii.xs),
                  builder: (context, state) => Text(
                    label,
                    style: typography.body.copyWith(
                      color: colors.textPrimary,
                      decoration: state.hovered
                          ? TextDecoration.underline
                          : null,
                      decorationColor: colors.textSecondary,
                    ),
                  ),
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
