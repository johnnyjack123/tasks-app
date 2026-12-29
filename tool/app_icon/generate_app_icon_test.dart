// Writes the app icon for Windows and Android from app_icon_painter.dart.
//
//   flutter test tool/app_icon/generate_app_icon_test.dart
//
// A test file, because flutter_tester is the simplest way to run dart:ui
// painting from the command line.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'app_icon_painter.dart';

Future<Uint8List> _png(
  int size, {
  IconLayer layer = IconLayer.full,
  double glyphScale = 1,
}) async {
  final recorder = PictureRecorder();
  paintAppIcon(
    Canvas(recorder),
    size.toDouble(),
    layer: layer,
    glyphScale: glyphScale,
  );
  final image = await recorder.endRecording().toImage(size, size);
  final data = await image.toByteData(format: ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

/// An .ico with PNG-compressed entries, which Windows reads since Vista.
Uint8List _ico(Map<int, Uint8List> pngs) {
  final header = BytesBuilder();
  final images = BytesBuilder();
  void u8(int v) => header.addByte(v);
  void u16(int v) => header.add(
    (ByteData(2)..setUint16(0, v, Endian.little)).buffer.asUint8List(),
  );
  void u32(int v) => header.add(
    (ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List(),
  );

  u16(0);
  u16(1);
  u16(pngs.length);
  var offset = 6 + 16 * pngs.length;
  for (final MapEntry(key: size, value: png) in pngs.entries) {
    u8(size >= 256 ? 0 : size);
    u8(size >= 256 ? 0 : size);
    u8(0);
    u8(0);
    u16(1);
    u16(32);
    u32(png.length);
    u32(offset);
    offset += png.length;
    images.add(png);
  }
  return (header..add(images.takeBytes())).takeBytes();
}

// The adaptive icon shows the middle 72 of its 108 dp; this keeps the glyph
// the same size relative to the visible plate as on the full icon.
const _adaptiveGlyphScale = 0.76;

const _densities = {
  'mdpi': 1.0,
  'hdpi': 1.5,
  'xhdpi': 2.0,
  'xxhdpi': 3.0,
  'xxxhdpi': 4.0,
};

void main() {
  test('generate app icons', () async {
    final windowsSizes = [16, 20, 24, 32, 40, 48, 64, 96, 128, 256];
    File('windows/runner/resources/app_icon.ico').writeAsBytesSync(
      _ico({for (final size in windowsSizes) size: await _png(size)}),
    );

    // The Linux desktop entry scales this one down where it needs less.
    File('linux/runner/resources/app_icon.png')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(await _png(256));

    const res = 'android/app/src/main/res';
    for (final MapEntry(key: name, value: scale) in _densities.entries) {
      File(
        '$res/mipmap-$name/ic_launcher.png',
      ).writeAsBytesSync(await _png((48 * scale).round()));
      File('$res/mipmap-$name/ic_launcher_foreground.png').writeAsBytesSync(
        await _png(
          (108 * scale).round(),
          layer: IconLayer.glyph,
          glyphScale: _adaptiveGlyphScale,
        ),
      );
    }

    final preview = Platform.environment['ICON_PREVIEW'];
    if (preview != null) {
      for (final size in [256, 48, 32, 24, 16]) {
        File('$preview/icon_$size.png').writeAsBytesSync(await _png(size));
      }
      File(
        '$preview/icon_adaptive_bg.png',
      ).writeAsBytesSync(await _png(432, layer: IconLayer.background));
      File('$preview/icon_adaptive_fg.png').writeAsBytesSync(
        await _png(
          432,
          layer: IconLayer.glyph,
          glyphScale: _adaptiveGlyphScale,
        ),
      );
    }
  });
}
