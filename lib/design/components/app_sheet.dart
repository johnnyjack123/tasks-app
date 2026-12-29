import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoLocalizations;
import 'package:flutter/gestures.dart' show kMinFlingVelocity;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';

/// Shows [builder] in a sheet that slides up from the bottom edge over a
/// scrim, as phones do: it rides on the keyboard, and a tap on the scrim or
/// a drag down sends it away.
///
/// Completes with the value the sheet was popped with once it has slid
/// away, not when it starts to: what the caller then changes, such as a
/// new row, happens in view. (Rows added under a closing sheet also break
/// the semantics tree's update, which the sheet still blocks.)
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  final tokens = context.tokens;
  final motion = tokens.motion;
  final route = RawDialogRoute<T>(
    barrierDismissible: true,
    barrierLabel: CupertinoLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: tokens.colors.scrim,
    transitionDuration: motion.emphasized,
    pageBuilder: (context, _, _) => _SheetFrame(child: builder(context)),
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: motion.emphasizedCurve,
        reverseCurve: motion.exitCurve,
      );
      return SlideTransition(
        position: Tween(
          begin: const Offset(0, 1),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      );
    },
  );
  unawaited(Navigator.of(context, rootNavigator: true).push(route));
  return route.completed;
}

class _SheetFrame extends StatefulWidget {
  const _SheetFrame({required this.child});

  final Widget child;

  @override
  State<_SheetFrame> createState() => _SheetFrameState();
}

class _SheetFrameState extends State<_SheetFrame> {
  double _drag = 0;
  double _height = 1;

  void _end(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final away =
        velocity > kMinFlingVelocity ||
        _drag > _height * context.tokens.metrics.sheetDismissFraction;
    if (away) {
      Navigator.of(context).pop();
    } else {
      setState(() => _drag = 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final metrics = tokens.metrics;
    final media = MediaQuery.of(context);
    final radius = Radius.circular(tokens.radii.xl);

    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: metrics.pageMaxWidth),
          child: GestureDetector(
            onVerticalDragUpdate: (details) => setState(
              () => _drag = (_drag + (details.primaryDelta ?? 0)).clamp(
                0,
                double.infinity,
              ),
            ),
            onVerticalDragEnd: _end,
            child: AnimatedSlide(
              offset: Offset(0, _drag / _height),
              duration: _drag == 0 ? tokens.motion.quick : Duration.zero,
              curve: tokens.motion.enterCurve,
              child: _Measure(
                onHeight: (height) => _height = height,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.surfaceOverlay,
                    borderRadius: BorderRadius.vertical(top: radius),
                    boxShadow: tokens.elevation.overlay.shadows,
                  ),
                  child: SafeArea(
                    top: false,
                    // The keyboard covers the system bar already.
                    bottom: media.viewInsets.bottom == 0,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(height: spacing.xs),
                        Center(
                          child: Container(
                            width: metrics.grabberWidth,
                            height: metrics.grabberHeight,
                            decoration: BoxDecoration(
                              color: colors.separator,
                              borderRadius: BorderRadius.circular(
                                tokens.radii.pill,
                              ),
                            ),
                          ),
                        ),
                        Flexible(child: widget.child),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Reports its child's height after layout, for the drag to measure by.
class _Measure extends SingleChildRenderObjectWidget {
  const _Measure({required this.onHeight, super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasure(onHeight);

  @override
  void updateRenderObject(BuildContext context, _RenderMeasure renderObject) {
    renderObject.onHeight = onHeight;
  }
}

class _RenderMeasure extends RenderProxyBox {
  _RenderMeasure(this.onHeight);

  ValueChanged<double> onHeight;

  @override
  void performLayout() {
    super.performLayout();
    onHeight(size.height);
  }
}
