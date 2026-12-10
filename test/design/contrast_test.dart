import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/design/design.dart';

/// WCAG 2.x contrast ratio; translucent colours must be composited first.
double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

const double textMin = 4.5;
const double uiMin = 3.0;

/// What a flat [backdrop] looks like through Liquid Glass: saturated (a
/// blur leaves flat colour as it is), tinted, and, near the top edge, lit by
/// the sheen. Mirrors the passes in `AppSurface`.
List<Color> throughGlass(AppGlass glass, Color backdrop) {
  final s = glass.saturation;
  const r = 0.2126, g = 0.7152, b = 0.0722;
  double channel(double own, double luma) =>
      (luma * (1 - s) + own * s).clamp(0.0, 1.0);
  final luma = r * backdrop.r + g * backdrop.g + b * backdrop.b;
  final saturated = Color.from(
    alpha: 1,
    red: channel(backdrop.r, luma),
    green: channel(backdrop.g, luma),
    blue: channel(backdrop.b, luma),
  );
  final tinted = Color.alphaBlend(glass.tint, saturated);
  return [tinted, Color.alphaBlend(glass.sheen, tinted)];
}

/// What Mica makes of a flat wallpaper colour: its hue and saturation at the
/// tint's luminosity (the "luminosity" blend of the W3C compositing spec),
/// veiled by the tint. Mirrors `AppWallpaperBackdrop`.
Color throughMica(AppBackdrop backdrop, Color wallpaper) {
  double lum(double r, double g, double b) => 0.3 * r + 0.59 * g + 0.11 * b;
  final tint = backdrop.tint;
  final shift =
      lum(tint.r, tint.g, tint.b) - lum(wallpaper.r, wallpaper.g, wallpaper.b);
  var rgb = [wallpaper.r + shift, wallpaper.g + shift, wallpaper.b + shift];
  final l = lum(rgb[0], rgb[1], rgb[2]);
  final low = rgb.reduce(math.min);
  final high = rgb.reduce(math.max);
  if (low < 0) rgb = [for (final c in rgb) l + (c - l) * l / (l - low)];
  if (high > 1) {
    rgb = [for (final c in rgb) l + (c - l) * (1 - l) / (high - l)];
  }
  final blended = Color.from(
    alpha: 1,
    red: rgb[0].clamp(0.0, 1.0),
    green: rgb[1].clamp(0.0, 1.0),
    blue: rgb[2].clamp(0.0, 1.0),
  );
  return Color.alphaBlend(
    tint.withValues(alpha: backdrop.tintOpacity),
    blended,
  );
}

void main() {
  for (final (variant, colors) in [
    ('', AppColors.light()),
    ('', AppColors.dark()),
    (' phone', AppColors.light(phone: true)),
    (' phone', AppColors.dark(phone: true)),
  ]) {
    final mode = '${colors.brightness.name}$variant';
    final selectedRow = Color.alphaBlend(colors.fillSelected, colors.sidebar);
    final hoveredRow = Color.alphaBlend(colors.fillHover, colors.sidebar);
    final searchField = Color.alphaBlend(colors.fillField, colors.sidebar);
    final fieldOnOverlay = Color.alphaBlend(
      colors.fillField,
      colors.surfaceOverlay,
    );
    final textSurfaces = {
      'canvas': colors.canvas,
      'sidebar': colors.sidebar,
      'surfaceRaised': colors.surfaceRaised,
      // Menus, toasts, the floating details panel and modals.
      'surfaceOverlay': colors.surfaceOverlay,
      'selected row': selectedRow,
      // A selected task in the content area (e.g. an overdue one).
      'selected task row': Color.alphaBlend(colors.fillSelected, colors.canvas),
      'hovered row': hoveredRow,
      // Search field, notes and chips in the docked details panel.
      'search field': searchField,
      // Notes and chips in the floating details panel.
      'field on overlay': fieldOnOverlay,
      'hovered chip on overlay': Color.alphaBlend(
        colors.fillSelected,
        colors.surfaceOverlay,
      ),
      // A row while a dragged task hovers over its middle.
      'drop target row': Color.alphaBlend(colors.accent.tint, colors.canvas),
    };
    // Surfaces that carry accent, danger and placeholder text.
    const panelSurfaces = [
      'canvas',
      'sidebar',
      'surfaceOverlay',
      'search field',
      'field on overlay',
    ];

    void expectContrast(String what, Color fg, Color bg, double min) {
      final ratio = contrast(fg, bg);
      expect(
        ratio,
        greaterThanOrEqualTo(min),
        reason: '$mode: $what is ${ratio.toStringAsFixed(2)}:1, needs $min:1',
      );
    }

    group('$mode contrast', () {
      test('text on Liquid Glass over the app surfaces', () {
        // Glass floats over the app itself; a blur averages what lies
        // beneath, so the flat surfaces are the realistic backdrops. A
        // saturated accent fill (a selected tile) is the worst case.
        final glass = AppGlass.of(colors.brightness);
        for (final name in ['canvas', 'sidebar', 'surfaceRaised']) {
          for (final surface in throughGlass(glass, textSurfaces[name]!)) {
            for (final (role, color) in [
              ('textPrimary', colors.textPrimary),
              ('textSecondary', colors.textSecondary),
              ('textDanger', colors.textDanger),
              ('accentText', colors.accentText),
            ]) {
              expectContrast(
                '$role on glass over $name',
                color,
                surface,
                textMin,
              );
            }
            // Placeholders are hints, held to the UI minimum as elsewhere.
            final field = Color.alphaBlend(colors.fillField, surface);
            expectContrast(
              'textPlaceholder in a field on glass over $name',
              colors.textPlaceholder,
              field,
              uiMin,
            );
          }
        }
        for (final surface in throughGlass(glass, colors.accent.fill)) {
          expectContrast(
            'textPrimary on glass over accent.fill',
            colors.textPrimary,
            surface,
            textMin,
          );
        }
      });

      test('sidebar text over the Mica backdrop', () {
        // Saturated primaries are the worst case: the blur of a real
        // wallpaper only averages them towards grey.
        final backdrop = AppBackdrop.of(colors.brightness);
        for (final wallpaper in const [
          Color(0xFFFF0000),
          Color(0xFF00FF00),
          Color(0xFF0000FF),
          Color(0xFFFFFF00),
          Color(0xFF00FFFF),
          Color(0xFFFF00FF),
          Color(0xFFFFFFFF),
          Color(0xFF000000),
        ]) {
          final name = wallpaper.toARGB32().toRadixString(16);
          final sidebar = Color.alphaBlend(
            colors.sidebarOverBackdrop,
            throughMica(backdrop, wallpaper),
          );
          for (final (role, color) in [
            ('textPrimary', colors.textPrimary),
            ('textSecondary', colors.textSecondary),
          ]) {
            expectContrast('$role over Mica of $name', color, sidebar, textMin);
          }
          expectContrast(
            'textPrimary on a selected row over Mica of $name',
            colors.textPrimary,
            Color.alphaBlend(colors.fillSelected, sidebar),
            textMin,
          );
          expectContrast(
            'textPlaceholder in the search field over Mica of $name',
            colors.textPlaceholder,
            Color.alphaBlend(colors.fillField, sidebar),
            uiMin,
          );
        }
      });

      test('primary and secondary text on every surface', () {
        textSurfaces.forEach((name, surface) {
          expectContrast(
            'textPrimary on $name',
            colors.textPrimary,
            surface,
            textMin,
          );
          expectContrast(
            'textSecondary on $name',
            colors.textSecondary,
            surface,
            textMin,
          );
        });
      });

      test('placeholder text', () {
        for (final name in panelSurfaces) {
          expectContrast(
            'textPlaceholder on $name',
            colors.textPlaceholder,
            textSurfaces[name]!,
            uiMin,
          );
        }
      });

      test('status and accent text', () {
        // Danger text sits on rows and panels (overdue dates, delete
        // buttons), never inside a field.
        for (final name in [
          'canvas',
          'sidebar',
          'surfaceOverlay',
          'selected task row',
        ]) {
          expectContrast(
            'textDanger on $name',
            colors.textDanger,
            textSurfaces[name]!,
            textMin,
          );
        }
        for (final name in panelSurfaces) {
          expectContrast(
            'accentText on $name',
            colors.accentText,
            textSurfaces[name]!,
            textMin,
          );
        }
        expectContrast(
          'accent.onFill on accent.fill',
          colors.accent.onFill,
          colors.accent.fill,
          textMin,
        );
      });

      test('control outlines and focus ring', () {
        expectContrast(
          'borderStrong on canvas',
          colors.borderStrong,
          colors.canvas,
          uiMin,
        );
        expectContrast(
          'borderStrong on surfaceRaised',
          colors.borderStrong,
          colors.surfaceRaised,
          uiMin,
        );
        for (final name in ['canvas', 'sidebar', 'surfaceOverlay']) {
          expectContrast(
            'focusRing on $name',
            colors.focusRing,
            textSurfaces[name]!,
            uiMin,
          );
        }
      });

      test('close caption button glyph', () {
        for (final (name, fill) in [
          ('windowClose', colors.windowClose),
          ('windowClosePressed', colors.windowClosePressed),
        ]) {
          expectContrast(
            'onWindowClose on $name',
            colors.onWindowClose,
            fill,
            uiMin,
          );
        }
      });

      for (final hue in AppHue.values) {
        test('hue ${hue.name}', () {
          final accent = colors.hue(hue);
          expectContrast(
            '${hue.name}.onFill on fill',
            accent.onFill,
            accent.fill,
            textMin,
          );
          expectContrast(
            '${hue.name}.text on canvas',
            accent.text,
            colors.canvas,
            textMin,
          );
          expectContrast(
            '${hue.name}.control on canvas',
            accent.control,
            colors.canvas,
            uiMin,
          );
          // The border of a list or tile while a task is dragged over it.
          expectContrast(
            '${hue.name}.control on its drop tint',
            accent.control,
            Color.alphaBlend(accent.tint, colors.canvas),
            uiMin,
          );
        });
      }
    });
  }
}
