// The Liquid Glass rim shader runs only with Impeller. Run this file with
//
//   flutter test --enable-impeller test/design/glass_shader_test.dart
//
// Without Impeller its tests are skipped. Set GLASS_PREVIEW to a folder to
// also get the rendered images.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/design/design.dart';

const _panel = Rect.fromLTWH(100, 80, 240, 120);

/// Vertical stripes: red left of the panel, blue under its left part,
/// so a refracting rim shows red inside the panel's left edge.
class _Stripes extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFFFFFFF),
    );
    canvas.drawRect(
      Rect.fromLTRB(0, 0, _panel.left, size.height),
      Paint()..color = const Color(0xFFFF0000),
    );
    canvas.drawRect(
      Rect.fromLTRB(_panel.left, 0, _panel.left + 60, size.height),
      Paint()..color = const Color(0xFF0000FF),
    );
    for (var y = 0.0; y < size.height; y += 16) {
      canvas.drawRect(
        Rect.fromLTWH(_panel.left + 120, y, size.width, 6),
        Paint()..color = const Color(0xFF00A000),
      );
    }
  }

  @override
  bool shouldRepaint(_Stripes oldDelegate) => false;
}

void main() {
  final skip = !ui.ImageFilter.isShaderFilterSupported;

  Future<ui.Image> render(WidgetTester tester, double ratio) async {
    tester.view.physicalSize = const Size(440, 280) * ratio;
    tester.view.devicePixelRatio = ratio;
    addTearDown(tester.view.reset);
    await tester.runAsync(AppGlassShader.load);
    expect(AppGlassShader.program, isNotNull);

    final key = GlobalKey();
    await tester.pumpWidget(
      CupertinoApp(
        home: AppThemeHost(
          controller: ThemeController(
            mode: AppThemeMode.light,
            config: const AppThemeConfig(material: AppMaterial.glass),
          ),
          child: RepaintBoundary(
            key: key,
            child: Stack(
              children: [
                Positioned.fill(child: CustomPaint(painter: _Stripes())),
                Positioned.fromRect(
                  rect: _panel,
                  child: const AppSurface(
                    level: AppSurfaceLevel.overlay,
                    child: SizedBox.expand(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = (await tester.runAsync(
      () => boundary.toImage(pixelRatio: ratio),
    ))!;
    final folder = Platform.environment['GLASS_PREVIEW'];
    if (folder != null) {
      final png = (await tester.runAsync(
        () => image.toByteData(format: ui.ImageByteFormat.png),
      ))!;
      File(
        '$folder/glass_x$ratio.png',
      ).writeAsBytesSync(png.buffer.asUint8List());
    }
    return image;
  }

  Future<Color> pixel(WidgetTester tester, ui.Image image, Offset at) async {
    final data = (await tester.runAsync(
      () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
    ))!;
    final x = at.dx.round(), y = at.dy.round();
    final i = (y * image.width + x) * 4;
    return Color.fromARGB(
      data.getUint8(i + 3),
      data.getUint8(i),
      data.getUint8(i + 1),
      data.getUint8(i + 2),
    );
  }

  for (final ratio in [1.0, 2.5]) {
    testWidgets('the rim shows what lies beyond the edge, at ${ratio}x', (
      tester,
    ) async {
      final image = await render(tester, ratio);
      // Just inside the left edge, half-way down: the red beyond the edge.
      final rim = await pixel(
        tester,
        image,
        (_panel.centerLeft + const Offset(2, 0)) * ratio,
      );
      // Past the rim the backdrop is the blue beneath, blurred and tinted.
      final middle = await pixel(
        tester,
        image,
        (_panel.centerLeft + const Offset(40, 0)) * ratio,
      );
      expect(rim.r, greaterThan(rim.b), reason: 'rim $rim');
      expect(middle.b, greaterThan(middle.r), reason: 'middle $middle');
    }, skip: skip);
  }
}
