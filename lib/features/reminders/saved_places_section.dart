import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import 'location_sheet.dart';
import 'place_finder.dart';
import 'saved_places.dart';

/// The places saved under a name, as a section of the settings page: to
/// add, rename or remove them. New ones are also saved where a place is
/// picked for a task.
class SavedPlacesSection extends StatelessWidget {
  const SavedPlacesSection({super.key, required this.controller, this.places});

  final SavedPlacesController controller;

  /// Finds places to add; null where the platform cannot.
  final PlaceFinder? places;

  Future<void> _rename(BuildContext context, SavedPlace place) async {
    final name = await showAppModal<String>(
      context: context,
      dismissLabel: AppLocalizations.of(context).cancel,
      builder: (_) => _RenamePanel(place: place),
    );
    if (name != null && name.isNotEmpty && name != place.name) {
      controller.rename(place, name);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final places = controller.places;
        return AppFormSection(
          header: l10n.placesSaved,
          footer: places.isEmpty ? l10n.placesEmpty : l10n.placesFooter,
          children: [
            for (final place in places)
              AppFormRow(
                leading: AppIconBadge(
                  icon: AppIcons.location,
                  accent: tokens.colors.hue(AppHue.blue),
                  square: true,
                ),
                title: place.name,
                subtitle: place.address.isEmpty ? null : place.address,
                semanticLabel: l10n.placeRename(place.name),
                onPressed: () => _rename(context, place),
                trailing: AppIconButton(
                  icon: AppIcons.delete,
                  semanticLabel: l10n.placeRemove(place.name),
                  danger: true,
                  onPressed: () => controller.remove(place),
                ),
              ),
            if (this.places case final finder?)
              AppFormRow(
                leading: AppIconBadge(
                  icon: AppIcons.addPlain,
                  accent: tokens.colors.hue(AppHue.blue),
                  square: true,
                ),
                title: l10n.placeAdd,
                accent: true,
                onPressed: () =>
                    showPlaceSaver(context, places: finder, saved: controller),
              ),
          ],
        );
      },
    );
  }
}

class _RenamePanel extends StatefulWidget {
  const _RenamePanel({required this.place});

  final SavedPlace place;

  @override
  State<_RenamePanel> createState() => _RenamePanelState();
}

class _RenamePanelState extends State<_RenamePanel> {
  late final _name = TextEditingController(text: widget.place.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _done() => Navigator.of(context).pop(_name.text.trim());

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final spacing = tokens.spacing;
    final l10n = AppLocalizations.of(context);
    return AppModalPanel(
      width: tokens.metrics.inspectorWidth,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            controller: _name,
            label: l10n.placeName,
            placeholder: l10n.placeNameHint,
            autofocus: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _done(),
          ),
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
                label: l10n.placeSave,
                variant: AppButtonVariant.filled,
                onPressed: _done,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
