import 'package:flutter/material.dart'
    show
        ColorScheme,
        DatePickerEntryMode,
        ThemeData,
        Theme,
        TimeOfDay,
        TimePickerEntryMode,
        showDatePicker,
        showTimePicker;
import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import '../tokens/app_colors.dart';

/// Asks for a day in Android's own calendar dialog, the one phones know
/// from Google's apps. Null if the dialog was cancelled.
Future<DateTime?> showAppDatePicker(
  BuildContext context, {
  required DateTime initial,
  required DateTime first,
  required DateTime last,
  DateTime? today,
  AppAccent? accent,
}) {
  final theme = _materialTheme(context, accent);
  return showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: first,
    lastDate: last,
    currentDate: today,
    initialEntryMode: DatePickerEntryMode.calendarOnly,
    builder: (context, child) => Theme(data: theme, child: child!),
  );
}

/// Asks for a time of day on Android's clock dial, turned with a finger.
/// Null if the dialog was cancelled.
Future<Duration?> showAppTimePicker(
  BuildContext context, {
  required Duration initial,
  AppAccent? accent,
}) async {
  final theme = _materialTheme(context, accent);
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(
      hour: initial.inHours % 24,
      minute: initial.inMinutes % 60,
    ),
    initialEntryMode: TimePickerEntryMode.dial,
    builder: (context, child) => Theme(data: theme, child: child!),
  );
  return time == null ? null : Duration(hours: time.hour, minutes: time.minute);
}

/// Material's colours and type from the app's tokens, so the dialogs look
/// like Google's but in the app's accent, font and light or dark.
ThemeData _materialTheme(BuildContext context, AppAccent? accent) {
  final tokens = context.tokens;
  final colors = tokens.colors;
  final tint = accent ?? colors.accent;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: tint.fill,
        brightness: colors.brightness,
      ).copyWith(
        primary: tint.fill,
        onPrimary: tint.onFill,
        surface: colors.surfaceOverlay,
        onSurface: colors.textPrimary,
        onSurfaceVariant: colors.textSecondary,
      );
  return ThemeData(
    colorScheme: scheme,
    fontFamily: tokens.typography.body.fontFamily,
    // The picker's buttons and dial take finger-sized targets on phones.
    platform: tokens.platform,
  );
}
