import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import '../tokens/app_backdrop.dart';

/// Mica-style window background: the blurred desktop wallpaper behind the
/// window, brought to the theme's lightness and veiled with its tint.
///
/// Windows cannot show its own Mica through a Flutter window, whose surface
/// reaches the compositor opaque, so the app paints the same recipe itself.
/// Like Mica it falls back to the plain tint while the window is inactive.
class AppWallpaperBackdrop extends StatelessWidget {
  const AppWallpaperBackdrop({
    super.key,
    required this.image,
    required this.region,
    this.active = true,
  });

  /// The wallpaper, already blurred (see [AppBackdrop.blurFraction]); null
  /// while it loads or when it cannot be read.
  final ui.Image? image;

  /// The part of [image], in its pixels, that lies behind the window.
  final Rect? region;

  /// Whether the window is focused.
  final bool active;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final backdrop = tokens.backdrop;
    final image = this.image;
    final region = this.region;
    final visible = image != null && region != null && active;

    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: backdrop.tint),
          AnimatedOpacity(
            opacity: visible ? 1 : 0,
            duration: tokens.motion.standard,
            curve: tokens.motion.standardCurve,
            child: image == null || region == null
                ? const SizedBox.expand()
                : CustomPaint(
                    painter: _WallpaperPainter(
                      image: image,
                      region: region,
                      backdrop: backdrop,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _WallpaperPainter extends CustomPainter {
  _WallpaperPainter({
    required this.image,
    required this.region,
    required this.backdrop,
  });

  final ui.Image image;
  final Rect region;
  final AppBackdrop backdrop;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas
      ..drawRect(bounds, Paint()..color = backdrop.tint)
      ..drawImageRect(
        image,
        region,
        bounds,
        Paint()..filterQuality = FilterQuality.medium,
      )
      // Mica's recipe: the wallpaper keeps its hue and saturation but takes
      // the tint's lightness, then the tint veils it.
      ..drawRect(
        bounds,
        Paint()
          ..color = backdrop.tint
          ..blendMode = BlendMode.luminosity,
      )
      ..drawRect(
        bounds,
        Paint()..color = backdrop.tint.withValues(alpha: backdrop.tintOpacity),
      );
  }

  @override
  bool shouldRepaint(_WallpaperPainter old) =>
      old.image != image || old.region != region || old.backdrop != backdrop;
}
