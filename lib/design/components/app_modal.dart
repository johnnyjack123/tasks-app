import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import 'app_surface.dart';

/// Shows [builder] centered above a scrim; Escape or a click on the scrim
/// dismisses it.
Future<T?> showAppModal<T>({
  required BuildContext context,
  required String dismissLabel,
  required WidgetBuilder builder,
}) {
  final tokens = context.tokens;
  final motion = tokens.motion;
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
class AppModalPanel extends StatelessWidget {
  const AppModalPanel({super.key, required this.width, required this.child});

  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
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
