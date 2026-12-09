import 'dart:async';

import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import 'app_buttons.dart';
import 'app_surface.dart';

/// Hosts transient messages at the bottom of the window, e.g. "Aufgabe
/// gelöscht · Rückgängig".
class AppToastHost extends StatefulWidget {
  const AppToastHost({super.key, required this.child});

  final Widget child;

  /// Shows [message], replacing any visible toast.
  static void show(
    BuildContext context, {
    required String message,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final host = context.findAncestorStateOfType<_AppToastHostState>();
    assert(host != null, 'No AppToastHost above this widget.');
    host?._show(_ToastData(message, actionLabel, onAction));
  }

  @override
  State<AppToastHost> createState() => _AppToastHostState();
}

class _ToastData {
  _ToastData(this.message, this.actionLabel, this.onAction);

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Key key = UniqueKey();
}

class _AppToastHostState extends State<AppToastHost> {
  _ToastData? _current;
  Timer? _timer;

  void _show(_ToastData toast) {
    _timer?.cancel();
    setState(() => _current = toast);
    _timer = Timer(context.tokens.motion.toastDisplay, _dismiss);
  }

  void _dismiss() {
    _timer?.cancel();
    if (mounted) setState(() => _current = null);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final motion = tokens.motion;
    final current = _current;

    return Stack(
      children: [
        widget.child,
        Positioned(
          left: tokens.spacing.lg,
          right: tokens.spacing.lg,
          bottom: tokens.spacing.xl + MediaQuery.paddingOf(context).bottom,
          child: Center(
            child: AnimatedSwitcher(
              duration: motion.standard,
              reverseDuration: motion.exit,
              switchInCurve: motion.enterCurve,
              switchOutCurve: motion.exitCurve,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween(
                    begin: const Offset(0, 0.4),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: current == null
                  ? const SizedBox.shrink()
                  : AppToastView(
                      key: current.key,
                      message: current.message,
                      actionLabel: current.actionLabel,
                      onAction: () {
                        _dismiss();
                        current.onAction?.call();
                      },
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The visible toast; shown by [AppToastHost], public for the gallery.
class AppToastView extends StatelessWidget {
  const AppToastView({
    super.key,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final spacing = tokens.spacing;
    final actionLabel = this.actionLabel;

    return Semantics(
      liveRegion: true,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: tokens.metrics.toastMaxWidth),
        child: AppSurface(
          level: AppSurfaceLevel.overlay,
          borderRadius: BorderRadius.circular(tokens.radii.xl),
          padding: EdgeInsets.fromLTRB(
            spacing.lg,
            spacing.sm,
            actionLabel == null ? spacing.lg : spacing.sm,
            spacing.sm,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  message,
                  style: tokens.typography.body.copyWith(
                    color: tokens.colors.textPrimary,
                  ),
                ),
              ),
              if (actionLabel != null) ...[
                SizedBox(width: spacing.md),
                AppButton(label: actionLabel, onPressed: onAction),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
