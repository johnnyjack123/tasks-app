import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import 'app_sheet.dart';
import 'app_surface.dart';

/// Shows [builder] centered above a scrim; Escape or a click on the scrim
/// dismisses it.
///
/// On touch platforms it rises as a bottom sheet instead, like menus, so
/// every dialog on a phone comes from the same place and is in thumb reach.
/// The future then completes once the sheet has slid away (see
/// [showAppSheet]).
Future<T?> showAppModal<T>({
  required BuildContext context,
  required String dismissLabel,
  required WidgetBuilder builder,
}) {
  final tokens = context.tokens;
  final motion = tokens.motion;
  if (tokens.isTouchPlatform) {
    return showAppSheet<T>(
      context: context,
      builder: (context) => _InSheet(child: builder(context)),
    );
  }
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: dismissLabel,
    barrierColor: tokens.colors.scrim,
    transitionDuration: motion.standard,
    pageBuilder: (context, _, _) => SafeArea(
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(tokens.spacing.lg),
          child: builder(context),
        ),
      ),
    ),
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: motion.enterCurve,
        reverseCurve: motion.exitCurve,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween(
            begin: motion.popoverEnterScale,
            end: 1.0,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Content frame of a modal: an overlay surface with a fixed width.
///
/// Inside a sheet (touch) the sheet is the surface, so the panel only pads
/// and scrolls its content, which may meet the keyboard.
class AppModalPanel extends StatelessWidget {
  const AppModalPanel({super.key, required this.width, required this.child});

  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final spacing = tokens.spacing;
    if (context.dependOnInheritedWidgetOfExactType<_InSheet>() != null) {
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          spacing.lg,
          spacing.sm,
          spacing.lg,
          spacing.lg,
        ),
        child: child,
      );
    }
    return SizedBox(
      width: width,
      child: AppSurface(
        level: AppSurfaceLevel.overlay,
        borderRadius: BorderRadius.circular(tokens.radii.xl),
        padding: EdgeInsets.all(tokens.spacing.lg),
        child: child,
      ),
    );
  }
}

class _InSheet extends InheritedWidget {
  const _InSheet({required super.child});

  @override
  bool updateShouldNotify(_InSheet oldWidget) => false;
}
