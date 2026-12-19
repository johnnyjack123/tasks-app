import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../tasks/domain/models.dart';
import 'place_finder.dart';

/// A position with its uncertainty in metres.
typedef PlacePosition = ({double latitude, double longitude, double accuracy});

/// The PC's location through Windows (windows/runner/location.cpp), which
/// finds it by the Wi-Fi networks around; for picking places and for
/// [PlaceWatch]-style checks.
class WindowsPlaces implements PlaceFinder {
  WindowsPlaces({
    required this.watching,
    this._channel = const MethodChannel('todo_app/location'),
  });

  /// The setting whether the PC checks places itself (`PlaceWatch`); off
  /// unless the user turns it on, as Windows shows each look at the
  /// location.
  final ValueNotifier<bool> watching;
  final MethodChannel _channel;

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  @override
  bool get canSearch => false;

  @override
  bool get remindsHere => watching.value;

  /// Whether Windows lets desktop apps read the location.
  @override
  Future<bool> hasPermission() async => await _access() == 'allowed';

  /// Windows asks no desktop app; the setting is in the Settings app.
  @override
  Future<bool> requestPermission() async {
    if (await hasPermission()) return true;
    await _channel.invokeMethod<void>('openSettings');
    return false;
  }

  @override
  Future<({double latitude, double longitude})?> currentPosition() async {
    final at = await position();
    return at == null ? null : (latitude: at.latitude, longitude: at.longitude);
  }

  /// Where the PC is now; null without permission or a fix.
  Future<PlacePosition?> position() async {
    final Map<String, Object?>? result;
    try {
      result = await _channel.invokeMapMethod<String, Object?>('position');
    } on MissingPluginException {
      return null;
    }
    if (result == null) return null;
    return (
      latitude: (result['latitude']! as num).toDouble(),
      longitude: (result['longitude']! as num).toDouble(),
      accuracy: (result['accuracy']! as num).toDouble(),
    );
  }

  @override
  Future<List<TaskLocation>> search(String query) async => const [];

  @override
  Future<String?> addressAt(double latitude, double longitude) async => null;

  Future<String?> _access() async {
    try {
      return await _channel.invokeMethod<String>('access');
    } on MissingPluginException {
      return null;
    }
  }
}
