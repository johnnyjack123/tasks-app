import 'dart:async';
import 'dart:io' show Directory, FileSystemEvent, Platform;
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:window_manager/window_manager.dart';

import '../design/tokens/app_backdrop.dart';
import 'app_files.dart' show readingOnly;
import 'win32_desktop.dart';

/// What the Mica-style backdrop shows: the blurred desktop wallpaper, the
/// part of it behind the window, and whether the window is focused.
class WallpaperBackdrop extends ChangeNotifier {
  WallpaperBackdrop({this._image, this._region, this._active = true});

  ui.Image? _image;
  Rect? _region;
  bool _active;

  /// Already blurred; see [AppBackdrop.blurFraction].
  ui.Image? get image => _image;

  /// In pixels of [image].
  Rect? get region => _region;
  bool get active => _active;

  /// Replaces the given values; null leaves a value unchanged.
  @protected
  void updateBackdrop({ui.Image? image, Rect? region, bool? active}) {
    final changed =
        (image != null && image != _image) ||
        (region != null && region != _region) ||
        (active != null && active != _active);
    if (!changed) return;
    _image = image ?? _image;
    _region = region ?? _region;
    _active = active ?? _active;
    notifyListeners();
  }
}

/// How Windows lays the wallpaper out on a monitor
/// (HKCU\Control Panel\Desktop\WallpaperStyle).
enum WallpaperFit { fill, fit, stretch, center }

WallpaperFit wallpaperFitOf(String? style) => switch (style) {
  '6' => WallpaperFit.fit,
  '2' => WallpaperFit.stretch,
  '0' => WallpaperFit.center,
  // 10 is fill; span (22) is approximated by fill on each monitor.
  _ => WallpaperFit.fill,
};

/// The part of a wallpaper image behind [window], in pixels of an image of
/// [imageSize] that shows a wallpaper of [originalSize] laid out on
/// [monitor] with [fit]. Screen rectangles are in physical pixels.
Rect wallpaperRegion({
  required Size imageSize,
  required Size originalSize,
  required Rect monitor,
  required Rect window,
  required WallpaperFit fit,
}) {
  final Size shown;
  switch (fit) {
    case WallpaperFit.stretch:
      shown = monitor.size;
    case WallpaperFit.center:
      shown = originalSize;
    case WallpaperFit.fill || WallpaperFit.fit:
      final scaleX = monitor.width / originalSize.width;
      final scaleY = monitor.height / originalSize.height;
      final scale = fit == WallpaperFit.fill
          ? math.max(scaleX, scaleY)
          : math.min(scaleX, scaleY);
      shown = originalSize * scale;
  }
  final origin = monitor.center - shown.center(Offset.zero);
  final toImageX = imageSize.width / shown.width;
  final toImageY = imageSize.height / shown.height;
  return Rect.fromLTRB(
    (window.left - origin.dx) * toImageX,
    (window.top - origin.dy) * toImageY,
    (window.right - origin.dx) * toImageX,
    (window.bottom - origin.dy) * toImageY,
  );
}

/// Reads the wallpaper Windows currently shows and follows the window
/// across the screen.
class WindowsWallpaperBackdrop extends WallpaperBackdrop with WindowListener {
  WindowsWallpaperBackdrop._(this._path, this._hwnd);

  /// Read through a guard that may read this file alone ([readingOnly]).
  final String _path;
  final int _hwnd;
  StreamSubscription<FileSystemEvent>? _changes;
  Timer? _reload;
  Size _originalSize = Size.zero;
  WallpaperFit _fit = WallpaperFit.fill;

  static const _windowEvents = MethodChannel('todo_app/window_events');

  /// Mica leaves only broad colour fields, so a small copy is enough: about
  /// half a megabyte of texture.
  static const int _decodeWidth = 480;

  /// Null where there is no wallpaper to show: not on Windows, or Windows
  /// has not cached one. The wallpaper loads in the background, so the first
  /// frame does not wait for it.
  static WindowsWallpaperBackdrop? create() {
    if (!Platform.isWindows) return null;
    final appData = Platform.environment['APPDATA'];
    final hwnd = findRunnerWindow();
    if (appData == null || hwnd == null) return null;
    // Windows keeps the wallpaper it shows here, whatever its source
    // (picture, slideshow, Spotlight).
    final path = p.join(
      appData,
      'Microsoft',
      'Windows',
      'Themes',
      'TranscodedWallpaper',
    );
    if (readingOnly(path, (_) => true) == null) return null;

    final backdrop = WindowsWallpaperBackdrop._(path, hwnd);
    windowManager.addListener(backdrop);
    // Sent by the runner (flutter_window.cpp) on every move and resize.
    _windowEvents.setMethodCallHandler((call) async {
      if (call.method == 'geometryChanged') backdrop._follow();
    });
    // fsguard: allow(fsguard has no change notifications; this only watches, the reads go through readingOnly)
    backdrop._changes = Directory(p.dirname(path)).watch().listen(
      (event) {
        if (!event.path.endsWith('TranscodedWallpaper')) return;
        // A new wallpaper is written in several steps; wait for the last.
        backdrop._reload?.cancel();
        backdrop._reload = Timer(
          const Duration(milliseconds: 500),
          backdrop._load,
        );
      },
      // The folder cannot be watched: the wallpaper loaded at the start
      // stays until the next.
      onError: (Object error) => debugPrint('Wallpaper backdrop: $error'),
    );
    unawaited(
      windowManager.isFocused().then(
        (focused) => backdrop.updateBackdrop(active: focused),
      ),
    );
    unawaited(backdrop._load());
    return backdrop;
  }

  Future<void> _load() async {
    _fit = wallpaperFitOf(
      readUserRegistryString(r'Control Panel\Desktop', 'WallpaperStyle'),
    );
    final ui.Image image;
    try {
      final path = _path;
      // In an isolate, as fsguard reads synchronously: a few megabytes.
      final bytes = await Isolate.run(
        () => readingOnly(path, (guard) => guard.read(path)),
      );
      if (bytes == null) return;
      image = await _decodeBlurred(bytes);
    } on Exception catch (error) {
      // Mid-write or unreadable: keep the previous wallpaper.
      debugPrint('Wallpaper backdrop: $error');
      return;
    }
    final previous = this.image;
    updateBackdrop(image: image, region: _regionFor(image));
    // The painter's picture holds its own reference to the image.
    previous?.dispose();
  }

  Future<ui.Image> _decodeBlurred(Uint8List bytes) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    _originalSize = Size(
      descriptor.width.toDouble(),
      descriptor.height.toDouble(),
    );
    final codec = await descriptor.instantiateCodec(
      targetWidth: math.min(_decodeWidth, descriptor.width),
    );
    final frame = await codec.getNextFrame();
    codec.dispose();
    descriptor.dispose();
    buffer.dispose();

    final source = frame.image;
    final sigma = source.width * AppBackdrop.blurFraction;
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawImage(
      source,
      Offset.zero,
      Paint()
        // Clamped, so the edges do not fade to transparent.
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: sigma,
          sigmaY: sigma,
          tileMode: TileMode.clamp,
        ),
    );
    final picture = recorder.endRecording();
    final blurred = await picture.toImage(source.width, source.height);
    picture.dispose();
    source.dispose();
    return blurred;
  }

  Rect? _regionFor(ui.Image image) {
    final geometry = windowGeometry(_hwnd);
    if (geometry == null || _originalSize.isEmpty) return null;
    return wallpaperRegion(
      imageSize: Size(image.width.toDouble(), image.height.toDouble()),
      originalSize: _originalSize,
      monitor: geometry.monitor,
      window: geometry.client,
      fit: _fit,
    );
  }

  void _follow() {
    final image = this.image;
    if (image != null) updateBackdrop(region: _regionFor(image));
  }

  @override
  void onWindowFocus() => updateBackdrop(active: true);

  @override
  void onWindowBlur() => updateBackdrop(active: false);

  @override
  void dispose() {
    windowManager.removeListener(this);
    _windowEvents.setMethodCallHandler(null);
    unawaited(_changes?.cancel());
    _reload?.cancel();
    image?.dispose();
    super.dispose();
  }
}
