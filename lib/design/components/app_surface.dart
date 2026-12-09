import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import '../tokens/app_glass.dart';

/// How far a surface floats above the content.
enum AppSurfaceLevel {
  /// Cards and tiles.
  raised,

  /// Floating panels, menus, toasts and drag previews.
  overlay,
}

/// Background, separation and clipping of a floating or raised surface.
///
/// All panels go through this widget so the material of the theme (solid,
/// glass) can change in one place. Glass applies to [AppSurfaceLevel.overlay]
/// only: cards made of glass would sit on nothing worth seeing through.
class AppSurface extends StatelessWidget {
  const AppSurface({
    super.key,
    required this.level,
    required this.child,
    this.borderRadius,
    this.padding = EdgeInsets.zero,
  });

  final AppSurfaceLevel level;
  final Widget child;

  /// Defaults to the large radius.
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final radius = borderRadius ?? BorderRadius.circular(tokens.radii.lg);
    final isOverlay = level == AppSurfaceLevel.overlay;
    final style = isOverlay
        ? tokens.elevation.overlay
        : tokens.elevation.raised;
    final content = Padding(padding: padding, child: child);

    // High contrast asks for plain backgrounds, so glass falls back to solid.
    if (isOverlay && tokens.isGlass && !MediaQuery.highContrastOf(context)) {
      // The shadow is painted after the glass so the backdrop filters never
      // pick up the panel's own shadow.
      return CustomPaint(
        foregroundPainter: _GlassEdgePainter(
          radius: radius,
          glass: tokens.glass,
          width: tokens.metrics.hairline,
          shadows: style.shadows,
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Stack(
            children: [
              Positioned.fill(
                child: _GlassBackdrop(
                  glass: tokens.glass,
                  radius: radius,
                  refract: _refractionSupported(tokens.platform),
                  devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
                ),
              ),
              content,
            ],
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: style.decoration(
        color: isOverlay ? colors.surfaceOverlay : colors.surfaceRaised,
        radius: radius,
        hairline: tokens.metrics.hairline,
      ),
      child: ClipRRect(borderRadius: radius, child: content),
    );
  }
}

/// Edge refraction relies on how Skia maps a backdrop filter's matrix (see
/// [_RenderGlassBackdrop._bend]), checked by the glass goldens. Impeller
/// (mobile and Apple platforms) bends the rim with [AppGlassShader] instead;
/// without it those get the glass without the bent rim.
bool _refractionSupported(TargetPlatform platform) =>
    platform == TargetPlatform.windows ||
    platform == TargetPlatform.linux ||
    AppGlassShader.program != null;

/// The fragment shader that bends the rim of glass panels pixel by pixel
/// (`shaders/liquid_glass.frag`).
///
/// Shaders can filter the backdrop only with Impeller, the renderer on
/// Android and iOS; the Windows renderer imitates the rim with scaled
/// copies instead (see [_RenderGlassBackdrop._bend]).
abstract final class AppGlassShader {
  static ui.FragmentProgram? _program;

  /// Null until [load] succeeded, and where the renderer cannot run it.
  static ui.FragmentProgram? get program => _program;

  /// Loads the shader where it can run. Glass works without it, so a
  /// failure is only logged.
  static Future<void> load() async {
    if (!ui.ImageFilter.isShaderFilterSupported || _program != null) return;
    try {
      _program = await ui.FragmentProgram.fromAsset(
        'shaders/liquid_glass.frag',
      );
    } on Exception catch (error) {
      debugPrint('Liquid Glass shader unavailable: $error');
    }
  }
}

/// The blurred, saturated, tinted backdrop with a refracting rim.
class _GlassBackdrop extends LeafRenderObjectWidget {
  const _GlassBackdrop({
    required this.glass,
    required this.radius,
    required this.refract,
    required this.devicePixelRatio,
  });

  final AppGlass glass;
  final BorderRadius radius;
  final bool refract;
  final double devicePixelRatio;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderGlassBackdrop(
    glass: glass,
    radius: radius,
    refract: refract,
    devicePixelRatio: devicePixelRatio,
  );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderGlassBackdrop renderObject,
  ) {
    renderObject
      ..glass = glass
      ..radius = radius
      ..refract = refract
      ..devicePixelRatio = devicePixelRatio;
  }
}

class _RenderGlassBackdrop extends RenderBox {
  _RenderGlassBackdrop({
    required this._glass,
    required this._radius,
    required this._refract,
    required this._devicePixelRatio,
  });

  /// Concentric rings of the rim, each displacing the backdrop a bit less
  /// than the one outside it, so the bend fades towards the centre. Fewer
  /// rings show as steps; every ring costs another full-size blur pass.
  static const _rings = 3;

  AppGlass _glass;
  set glass(AppGlass value) {
    if (value == _glass) return;
    _glass = value;
    markNeedsPaint();
  }

  BorderRadius _radius;
  set radius(BorderRadius value) {
    if (value == _radius) return;
    _radius = value;
    markNeedsPaint();
  }

  bool _refract;
  set refract(bool value) {
    if (value == _refract) return;
    _refract = value;
    markNeedsPaint();
  }

  double _devicePixelRatio;
  set devicePixelRatio(double value) {
    if (value == _devicePixelRatio) return;
    _devicePixelRatio = value;
    markNeedsPaint();
  }

  ui.FragmentShader? _shader;

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    final glass = _glass;
    final bounds = Offset.zero & size;
    final shape = _radius.toRRect(bounds);
    final band = _refract
        ? glass.refractionBand.clamp(0.0, size.shortestSide / 2)
        : 0.0;

    void backdrop(Path clip, ui.ImageFilter filter) {
      context.pushClipPath(needsCompositing, offset, bounds, clip, (
        context,
        offset,
      ) {
        context.pushLayer(
          BackdropFilterLayer(filter: filter),
          (_, _) {},
          offset,
        );
      });
    }

    // Each pass reads what the previous ones left behind, so the passes are
    // ordered to keep that harmless: blur only (blurring a blur changes
    // little), rings from the inside out, each reaching one pixel into its
    // inner neighbour so their anti-aliased seams never expose the unblurred
    // backdrop, and the colour boost once, over everything, at the end.
    final blur = ui.ImageFilter.blur(
      sigmaX: glass.blurSigma,
      sigmaY: glass.blurSigma,
      tileMode: TileMode.mirror,
    );
    final program = AppGlassShader.program;
    if (program != null && band > 0) {
      // Bend first, blur after. The other way round the rim would show the
      // sharp content beyond the edge next to the frosted middle, with a
      // hard seam where one meets the other.
      final lensBand = glass.lensBand.clamp(0.0, size.shortestSide / 2);
      backdrop(Path()..addRRect(shape), _rimFilter(program, lensBand));
      backdrop(Path()..addRRect(shape), blur);
    } else {
      backdrop(Path()..addRRect(shape.deflate(band)), blur);
    }
    if (band > 0 && program == null) {
      for (var ring = _rings - 1; ring >= 0; ring--) {
        final outer = shape.deflate(band * ring / _rings);
        final inner = shape.deflate(band * (ring + 1) / _rings + 1);
        // Strongest at the very edge, in even steps towards the centre.
        final strength = (_rings - ring) / _rings;
        backdrop(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addRRect(outer)
            ..addRRect(inner),
          ui.ImageFilter.compose(
            outer: blur,
            inner: ui.ImageFilter.matrix(
              _bend(offset, glass.refraction * strength).storage,
              filterQuality: FilterQuality.medium,
            ),
          ),
        );
      }
    }
    backdrop(Path()..addRRect(shape), _saturate(glass.saturation));

    final canvas = context.canvas;
    final rect = bounds.shift(offset);
    canvas
      ..drawRRect(shape.shift(offset), Paint()..color = glass.tint)
      ..drawRRect(
        shape.shift(offset),
        Paint()
          ..shader = ui.Gradient.linear(
            rect.topCenter,
            rect.topCenter + Offset(0, rect.height * 0.5),
            [glass.sheen, glass.sheen.withValues(alpha: 0)],
          ),
      );
  }

  /// The rim shader set up for this box. It works in the backdrop
  /// texture's pixels, which on Impeller are the screen's physical pixels.
  ui.ImageFilter _rimFilter(ui.FragmentProgram program, double band) {
    final shader = _shader ??= program.fragmentShader();
    final ratio = _devicePixelRatio;
    final origin = localToGlobal(Offset.zero) * ratio;
    // Floats 0 and 1 hold the texture size, which the engine sets.
    shader
      ..setFloat(2, origin.dx)
      ..setFloat(3, origin.dy)
      ..setFloat(4, size.width * ratio)
      ..setFloat(5, size.height * ratio)
      ..setFloat(6, _radius.topLeft.x * ratio)
      ..setFloat(7, band * ratio)
      ..setFloat(8, _glass.lensRefraction * ratio)
      ..setFloat(9, _glass.dispersion);
    return ui.ImageFilter.shader(shader);
  }

  /// Saturation boost by [s] (1 = unchanged), with Rec. 709 luminance
  /// weights as in the standard saturate matrix.
  static ui.ColorFilter _saturate(double s) {
    const r = 0.2126, g = 0.7152, b = 0.0722;
    return ui.ColorFilter.matrix([
      r * (1 - s) + s, g * (1 - s), b * (1 - s), 0, 0, //
      r * (1 - s), g * (1 - s) + s, b * (1 - s), 0, 0, //
      r * (1 - s), g * (1 - s), b * (1 - s) + s, 0, 0, //
      0, 0, 0, 1, 0,
    ]);
  }

  /// A transform that shows, at this box's edge, the backdrop [displacement]
  /// logical pixels further in: a magnification about the box's centre, like
  /// the thick rim of a lens.
  ///
  /// Skia applies a backdrop filter's matrix in the canvas coordinates of the
  /// paint call, the space [offset] is in (measured: logical pixels from the
  /// enclosing layer's origin, independent of the device pixel ratio). It
  /// bends inwards because the filter only receives the backdrop under its
  /// clip; sampling beyond the edge would read empty pixels.
  Matrix4 _bend(Offset offset, double displacement) {
    final half = size.center(Offset.zero);
    final centre = offset + half;
    final kx = half.dx / (half.dx - math.min(displacement, half.dx / 2));
    final ky = half.dy / (half.dy - math.min(displacement, half.dy / 2));
    return Matrix4.translationValues(centre.dx, centre.dy, 0)
      ..scaleByDouble(kx, ky, 1, 1)
      ..translateByDouble(-centre.dx, -centre.dy, 0, 1);
  }
}

/// The level's shadows, clipped to outside the shape (under translucent
/// glass they would show through as a dark smudge), and the specular rim:
/// bright where light from the top-left catches the edge, fading into a
/// faint outline on the far side.
class _GlassEdgePainter extends CustomPainter {
  _GlassEdgePainter({
    required this.radius,
    required this.glass,
    required this.width,
    required this.shadows,
  });

  final BorderRadius radius;
  final AppGlass glass;
  final double width;
  final List<BoxShadow> shadows;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shape = radius.toRRect(rect);

    if (shadows.isNotEmpty) {
      var reach = 0.0;
      for (final s in shadows) {
        reach = math.max(
          reach,
          s.blurRadius * 2 + s.spreadRadius + s.offset.distance,
        );
      }
      canvas
        ..save()
        ..clipPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addRect(rect.inflate(reach))
            ..addRRect(shape),
        );
      for (final shadow in shadows) {
        canvas.drawRRect(
          shape.shift(shadow.offset).inflate(shadow.spreadRadius),
          shadow.toPaint(),
        );
      }
      canvas.restore();
    }

    canvas.drawRRect(
      shape.deflate(width / 2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..shader = ui.Gradient.linear(
          rect.topLeft,
          rect.bottomRight,
          [
            glass.highlight,
            glass.edge,
            glass.edge,
            glass.highlight.withValues(alpha: glass.highlight.a / 2),
          ],
          // A second, weaker glint at the bottom-right, like light passing
          // through the glass and catching the far edge.
          [0, 0.4, 0.8, 1],
        ),
    );
  }

  @override
  bool shouldRepaint(_GlassEdgePainter old) =>
      old.radius != radius ||
      old.glass != glass ||
      old.width != width ||
      !listEquals(old.shadows, shadows);
}
