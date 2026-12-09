import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import 'app_pressable.dart';

enum _Glyph { minimize, maximize, restore, close }

/// Minimize, maximize/restore and close buttons for a window without a
/// system title bar, shaped like Windows 11's caption buttons.
class AppWindowCaptionButtons extends StatelessWidget {
  const AppWindowCaptionButtons({
    super.key,
    required this.maximized,
    required this.onMinimize,
    required this.onToggleMaximize,
    required this.onClose,
    required this.minimizeLabel,
    required this.maximizeLabel,
    required this.restoreLabel,
    required this.closeLabel,
  });

  final bool maximized;
  final VoidCallback onMinimize;
  final VoidCallback onToggleMaximize;
  final VoidCallback onClose;

  /// Accessible labels, passed in because the design system has no strings.
  final String minimizeLabel;
  final String maximizeLabel;
  final String restoreLabel;
  final String closeLabel;

  /// Width the buttons occupy, so title bars can keep that corner free.
  static double widthOf(AppThemeData tokens) =>
      3 * tokens.metrics.captionButtonWidth;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _CaptionButton(
          glyph: _Glyph.minimize,
          label: minimizeLabel,
          onPressed: onMinimize,
        ),
        _CaptionButton(
          glyph: maximized ? _Glyph.restore : _Glyph.maximize,
          label: maximized ? restoreLabel : maximizeLabel,
          onPressed: onToggleMaximize,
        ),
        _CaptionButton(
          glyph: _Glyph.close,
          label: closeLabel,
          onPressed: onClose,
        ),
      ],
    );
  }
}

class _CaptionButton extends StatelessWidget {
  const _CaptionButton({
    required this.glyph,
    required this.label,
    required this.onPressed,
  });

  final _Glyph glyph;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final metrics = tokens.metrics;
    final isClose = glyph == _Glyph.close;

    return AppPressable(
      onPressed: onPressed,
      semanticLabel: label,
      enlargeHitTarget: false,
      focusRingRadius: BorderRadius.circular(tokens.radii.xs),
      builder: (context, state) {
        final active = state.hovered || state.pressed;
        final background = isClose && active
            ? (state.pressed ? colors.windowClosePressed : colors.windowClose)
            : state.pressed
            ? colors.fillPressed
            : state.hovered
            ? colors.fillHover
            : null;
        final foreground = isClose && active
            ? colors.onWindowClose
            : colors.textPrimary;
        return AnimatedContainer(
          duration: tokens.motion.quick,
          curve: tokens.motion.standardCurve,
          width: metrics.captionButtonWidth,
          height: metrics.captionHeight,
          color: background,
          child: CustomPaint(
            painter: _GlyphPainter(
              glyph,
              foreground,
              size: metrics.captionGlyphSize,
              stroke: metrics.hairline,
            ),
          ),
        );
      },
    );
  }
}

/// Draws the glyphs as hairlines, like Segoe Fluent Icons, without relying
/// on that font being installed.
class _GlyphPainter extends CustomPainter {
  _GlyphPainter(
    this.glyph,
    this.color, {
    required this.size,
    required this.stroke,
  });

  final _Glyph glyph;
  final Color color;
  final double size;
  final double stroke;

  @override
  void paint(Canvas canvas, Size bounds) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..isAntiAlias = true;
    final center = bounds.center(Offset.zero);
    // Snap to the pixel grid so the hairlines stay crisp.
    final box = Rect.fromCenter(
      center: center,
      width: size,
      height: size,
    ).shift(const Offset(0.5, 0.5));

    switch (glyph) {
      case _Glyph.minimize:
        canvas.drawLine(box.centerLeft, box.centerRight, paint);
      case _Glyph.maximize:
        canvas.drawRect(box, paint);
      case _Glyph.restore:
        // A front window plus the visible top-right edge of one behind it.
        final offset = size * 0.2;
        canvas.drawRect(
          Rect.fromLTRB(
            box.left,
            box.top + offset,
            box.right - offset,
            box.bottom,
          ),
          paint,
        );
        canvas.drawPath(
          Path()
            ..moveTo(box.left + offset, box.top + offset)
            ..lineTo(box.left + offset, box.top)
            ..lineTo(box.right, box.top)
            ..lineTo(box.right, box.bottom - offset)
            ..lineTo(box.right - offset, box.bottom - offset),
          paint,
        );
      case _Glyph.close:
        canvas
          ..drawLine(box.topLeft, box.bottomRight, paint)
          ..drawLine(box.topRight, box.bottomLeft, paint);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.glyph != glyph ||
      old.color != color ||
      old.size != size ||
      old.stroke != stroke;
}
