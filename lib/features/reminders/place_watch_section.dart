import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import 'windows_places.dart';

/// Whether this PC checks places itself, as a section of the settings
/// page; with a way to the Windows setting when Windows withholds the
/// location.
class PlaceWatchSection extends StatefulWidget {
  const PlaceWatchSection({super.key, required this.places});

  final WindowsPlaces places;

  @override
  State<PlaceWatchSection> createState() => _PlaceWatchSectionState();
}

class _PlaceWatchSectionState extends State<PlaceWatchSection> {
  bool? _permitted;

  /// The user comes back from the Settings app, maybe with the location on.
  late final _lifecycle = AppLifecycleListener(onResume: _refresh);

  @override
  void initState() {
    super.initState();
    _lifecycle;
    unawaited(_refresh());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!widget.places.watching.value) return;
    final permitted = await widget.places.hasPermission();
    if (mounted) setState(() => _permitted = permitted);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = AppLocalizations.of(context);
    final watching = widget.places.watching;

    return ValueListenableBuilder<bool>(
      valueListenable: watching,
      builder: (context, on, _) {
        final blocked = on && _permitted == false;
        return AppFormSection(
          header: l10n.placesWatchSection,
          footer: blocked ? l10n.locationPermissionPc : l10n.placesWatchFooter,
          footerAlert: blocked,
          children: [
            AppFormRow(
              leading: AppIconBadge(
                icon: AppIcons.location,
                accent: tokens.colors.hue(AppHue.blue),
                square: true,
              ),
              title: l10n.placesWatch,
              subtitle: l10n.placesWatchHint,
              trailing: AppSwitch(
                value: on,
                semanticLabel: l10n.placesWatch,
                onChanged: (value) {
                  watching.value = value;
                  unawaited(_refresh());
                },
              ),
            ),
            if (blocked)
              AppFormRow(
                title: l10n.locationOpenSettings,
                accent: true,
                onPressed: widget.places.requestPermission,
              ),
          ],
        );
      },
    );
  }
}
