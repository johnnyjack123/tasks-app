import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/platform/wallpaper_backdrop.dart';

void main() {
  const monitor = Rect.fromLTWH(0, 0, 1920, 1080);
  // A 4:3 wallpaper, decoded at a quarter of its width.
  const original = Size(2000, 1500);
  const image = Size(500, 375);

  Rect region(Rect window, WallpaperFit fit, {Rect screen = monitor}) =>
      wallpaperRegion(
        imageSize: image,
        originalSize: original,
        monitor: screen,
        window: window,
        fit: fit,
      );

  test('fill covers the monitor and crops the overhang evenly', () {
    // Scaled to 1920 x 1440, 180 px cut off at top and bottom.
    final full = region(monitor, WallpaperFit.fill);
    expect(full.left, closeTo(0, 1e-9));
    expect(full.right, closeTo(500, 1e-9));
    expect(full.top, closeTo(180 * 500 / 1920, 1e-9));
    expect(full.bottom, closeTo(375 - 180 * 500 / 1920, 1e-9));
  });

  test('a window maps to its share of the wallpaper', () {
    final left = region(
      const Rect.fromLTWH(0, 0, 960, 1080),
      WallpaperFit.stretch,
    );
    expect(left, rectMoreOrLessEquals(const Rect.fromLTWH(0, 0, 250, 375)));
  });

  test('fit letterboxes, so the window reaches past the image', () {
    final full = region(monitor, WallpaperFit.fit);
    expect(full.top, closeTo(0, 1e-9));
    expect(full.left, lessThan(0));
    expect(full.right, greaterThan(500));
  });

  test('a second monitor uses its own origin', () {
    const right = Rect.fromLTWH(1920, 0, 1920, 1080);
    expect(
      region(right, WallpaperFit.stretch, screen: right),
      rectMoreOrLessEquals(const Rect.fromLTWH(0, 0, 500, 375)),
    );
  });

  test('unknown styles fall back to fill', () {
    expect(wallpaperFitOf('10'), WallpaperFit.fill);
    expect(wallpaperFitOf('22'), WallpaperFit.fill);
    expect(wallpaperFitOf(null), WallpaperFit.fill);
    expect(wallpaperFitOf('6'), WallpaperFit.fit);
  });
}
