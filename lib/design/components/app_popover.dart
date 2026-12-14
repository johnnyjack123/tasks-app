import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import 'app_surface.dart';

/// Opens [builder] in a floating panel just below the widget that owns
/// [anchor], or above it where there is no room below. A click outside or
/// Escape closes it with null; the content closes it with a value through
/// the `close` it is given.
///
/// A desktop control: touch shows choices in sheets and dialogs instead.
Future<T?> showAppPopover<T>(
  BuildContext anchor, {
  required Widget Function(BuildContext context, ValueChanged<T?> close)
  builder,
}) {
  final overlay = Overlay.of(anchor, rootOverlay: true);
  final theme = AppTheme.of(anchor);
  final overlayBox = overlay.context.findRenderObject()! as RenderBox;
  final box = anchor.findRenderObject()! as RenderBox;
  final rect =
      overlayBox.globalToLocal(box.localToGlobal(Offset.zero)) & box.size;
  final rtl = Directionality.of(anchor) == TextDirection.rtl;

  final result = Completer<T?>();
  late final OverlayEntry entry;
  void close(T? value) {
    if (result.isCompleted) return;
    result.complete(value);
    entry.remove();
    entry.dispose();
  }

  entry = OverlayEntry(
    builder: (context) => AppThemeScope(
      data: theme,
      child: _PopoverOverlay(
        anchor: rect,
        alignEnd: rtl,
        onClose: () => close(null),
        child: Builder(builder: (context) => builder(context, close)),
      ),
    ),
  );
  overlay.insert(entry);
  return result.future;
}

class _PopoverOverlay extends StatelessWidget {
  const _PopoverOverlay({
    required this.anchor,
    required this.alignEnd,
    required this.onClose,
    required this.child,
  });

  final Rect anchor;
  final bool alignEnd;
  final VoidCallback onClose;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final motion = tokens.motion;
    final spacing = tokens.spacing;

    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
      },
      child: Actions(
        actions: {
          DismissIntent: CallbackAction<DismissIntent>(
            onInvoke: (_) {
              onClose();
              return null;
            },
          ),
        },
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onClose,
                onSecondaryTap: onClose,
              ),
            ),
            CustomSingleChildLayout(
              delegate: AppPopoverLayout(
                anchor: anchor,
                alignEnd: alignEnd,
                gap: spacing.xs,
                margin: spacing.sm,
              ),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: motion.quick,
                curve: motion.enterCurve,
                builder: (context, t, child) => Opacity(
                  opacity: t,
                  child: Transform.scale(
                    scale: lerpDouble(motion.popoverEnterScale, 1, t),
                    alignment: alignEnd
                        ? Alignment.topRight
                        : Alignment.topLeft,
                    child: child,
                  ),
                ),
                child: FocusScope(
                  autofocus: true,
                  child: AppSurface(
                    level: AppSurfaceLevel.overlay,
                    borderRadius: BorderRadius.circular(tokens.radii.md),
                    padding: EdgeInsets.all(spacing.xs),
                    child: child,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Places a floating panel below [anchor] with a [gap], from its start
/// edge or with [alignEnd] from its end edge; above it when it would not
/// fit below and fits better there, and always [margin] inside the screen.
class AppPopoverLayout extends SingleChildLayoutDelegate {
  AppPopoverLayout({
    required this.anchor,
    required this.alignEnd,
    required this.gap,
    required this.margin,
  });

  final Rect anchor;
  final bool alignEnd;
  final double gap;
  final double margin;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    return BoxConstraints.loose(
      Size(
        math.max(0, constraints.maxWidth - 2 * margin),
        math.max(0, constraints.maxHeight - 2 * margin),
      ),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final below = size.height - margin - (anchor.bottom + gap);
    final above = anchor.top - gap - margin;
    final y = childSize.height <= below || below >= above
        ? anchor.bottom + gap
        : anchor.top - gap - childSize.height;
    final x = alignEnd ? anchor.right - childSize.width : anchor.left;
    return Offset(
      x.clamp(margin, math.max(margin, size.width - margin - childSize.width)),
      y.clamp(
        margin,
        math.max(margin, size.height - margin - childSize.height),
      ),
    );
  }

  @override
  bool shouldRelayout(AppPopoverLayout oldDelegate) =>
      oldDelegate.anchor != anchor ||
      oldDelegate.alignEnd != alignEnd ||
      oldDelegate.gap != gap ||
      oldDelegate.margin != margin;
}
