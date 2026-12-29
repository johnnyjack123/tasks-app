import 'dart:math' as math;
import 'dart:ui';

/// The app's blue, the same as the blue list accent.
const iconBlue = Color(0xFF0A6CFF);
const _blueTop = Color(0xFF4A95FF);
const _blueBottom = Color(0xFF0558E0);

/// Which parts of the icon to paint, for the separate Android layers.
enum IconLayer {
  /// Plate and glyph: Windows, Linux and pre-8.0 Android.
  full,

  /// Full-bleed gradient behind an adaptive Android icon.
  background,

  /// The glyph alone, for the adaptive foreground and the themed (monochrome)
  /// icon of Android 13+.
  glyph,
}

/// Paints the icon into a [size]×[size] square.
///
/// The glyph is a completed check circle, the app's own symbol for a done
/// task. Strokes keep at least 1.5 px so the 16 px icon stays readable.
void paintAppIcon(
  Canvas canvas,
  double size, {
  IconLayer layer = IconLayer.full,
  double glyphScale = 1,
}) {
  final full = Offset.zero & Size.square(size);

  if (layer != IconLayer.glyph) {
    final plate = layer == IconLayer.full ? full.deflate(size * 0.0625) : full;
    final gradient = Paint()
      ..shader = Gradient.linear(plate.topCenter, plate.bottomCenter, const [
        _blueTop,
        _blueBottom,
      ]);
    if (layer == IconLayer.full) {
      final shape = RRect.fromRectAndRadius(
        plate,
        Radius.circular(plate.width * 0.225),
      );
      canvas.drawRRect(shape, gradient);
      // A faint light edge on top, as on Windows 11's own app icons.
      canvas.save();
      canvas.clipRRect(shape);
      canvas.drawRect(
        Rect.fromLTRB(
          plate.left,
          plate.top,
          plate.right,
          plate.top + plate.height * 0.5,
        ),
        Paint()
          ..shader = Gradient.linear(plate.topCenter, plate.center, [
            const Color(0x24FFFFFF),
            const Color(0x00FFFFFF),
          ]),
      );
      canvas.restore();
    } else {
      canvas.drawRect(plate, gradient);
    }
    if (layer == IconLayer.background) return;
  }

  final center = full.center;
  final radius = size * 0.25 * glyphScale;
  final ring = math.max(size * 0.06 * glyphScale, 1.5);
  final white = Paint()
    ..color = const Color(0xFFFFFFFF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = ring;
  canvas.drawCircle(center, radius - ring / 2, white);

  final r = radius;
  final check = Path()
    ..moveTo(center.dx - r * 0.42, center.dy + r * 0.02)
    ..lineTo(center.dx - r * 0.12, center.dy + r * 0.32)
    ..lineTo(center.dx + r * 0.44, center.dy - r * 0.28);
  canvas.drawPath(
    check,
    white
      ..strokeWidth = math.max(size * 0.07 * glyphScale, 1.5)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round,
  );
}
