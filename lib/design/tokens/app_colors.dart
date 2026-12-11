/// Semantic colour tokens for light and dark mode.
///
/// Primitive hex values live only in this file. Components read the semantic
/// roles on [AppColors]; they never pick a raw colour. Every foreground/background
/// pairing is covered by `test/design/contrast_test.dart`.
library;

import 'package:flutter/widgets.dart';

/// Colour a user can assign to a list.
///
/// Mirrors the Apple Reminders palette so lists synced from other CalDAV
/// clients map onto a familiar set.
enum AppHue {
  red,
  orange,
  yellow,
  green,
  mint,
  teal,
  cyan,
  blue,
  indigo,
  purple,
  pink,
  brown,
  graphite,
}

/// Colour roles derived from one [AppHue], each tuned for contrast.
@immutable
class AppAccent {
  const AppAccent({
    required this.fill,
    required this.onFill,
    required this.text,
    required this.control,
    required this.tint,
  });

  /// Solid background for icon badges and selected tiles.
  final Color fill;

  /// Foreground on [fill]; at least 4.5:1 against it.
  final Color onFill;

  /// Coloured text on the canvas; at least 4.5:1 against it.
  final Color text;

  /// Strokes and glyphs of controls (check rings, flags); at least 3:1 against
  /// the canvas, as WCAG 1.4.11 requires for state indicators.
  final Color control;

  /// Low-emphasis wash of [control], for hover feedback inside a control.
  final Color tint;
}

/// The semantic colour layer of a theme.
@immutable
class AppColors {
  const AppColors({
    required this.brightness,
    required this.canvas,
    required this.sidebar,
    required this.surfaceRaised,
    required this.surfaceOverlay,
    required this.fillHover,
    required this.fillPressed,
    required this.fillSelected,
    required this.fillField,
    required this.separator,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textPlaceholder,
    required this.textDanger,
    required this.accent,
    required this.accentText,
    required this.focusRing,
    required this.shadow,
    required this.disabledOpacity,
    required this.dragSourceOpacity,
    required this.scrim,
    required this.sidebarOverBackdrop,
    required this.windowClose,
    required this.windowClosePressed,
    required this.onWindowClose,
    required this.hues,
  });

  final Brightness brightness;

  /// Main content background.
  final Color canvas;

  /// Navigation sidebar background.
  final Color sidebar;

  /// Cards and tiles that sit on the sidebar or canvas.
  final Color surfaceRaised;

  /// Popovers, menus and sheets.
  final Color surfaceOverlay;

  /// Translucent state layers, composited over whatever surface is below.
  final Color fillHover;
  final Color fillPressed;
  final Color fillSelected;

  /// Resting background of text inputs such as the search field.
  final Color fillField;

  /// Decorative hairlines between rows; carries no information on its own.
  final Color separator;

  /// Outlines of unselected controls; at least 3:1 against the canvas.
  final Color borderStrong;

  final Color textPrimary;

  /// Metadata and labels; at least 4.5:1 on every surface, including a
  /// selected sidebar row.
  final Color textSecondary;

  /// Placeholders only. Meets 3:1, not 4.5:1: placeholders are a hint, the
  /// field's purpose is also conveyed by its icon or position.
  final Color textPlaceholder;

  final Color textDanger;

  /// App-wide accent (selection, primary actions).
  final AppAccent accent;

  /// Accent-coloured text on the canvas, e.g. inline actions.
  final Color accentText;

  final Color focusRing;

  /// Base colour for elevation shadows.
  final Color shadow;

  /// Opacity applied to disabled controls, which also lose hover and cursor
  /// feedback so the state is not conveyed by colour alone.
  final double disabledOpacity;

  /// Opacity of a row while a copy of it is being dragged.
  final double dragSourceOpacity;

  /// Dims content behind modal panels on narrow layouts.
  final Color scrim;

  /// Sidebar fill while the system backdrop (Mica) shows through: a light
  /// veil that keeps the backdrop visible.
  final Color sidebarOverBackdrop;

  /// The close caption button on hover and press, with its glyph colour;
  /// the same red Windows uses, in both modes.
  final Color windowClose;
  final Color windowClosePressed;
  final Color onWindowClose;

  final Map<AppHue, AppAccent> hues;

  /// Behind grouped rows, as on a settings page.
  Color get groupedBackground => sidebar;

  /// The rounded cards grouped rows sit on.
  Color get groupedCard => surfaceRaised;

  /// The colour roles for a list hue.
  AppAccent hue(AppHue hue) => hues[hue]!;

  /// [phone] darkens the grouped grey behind the sidebar's tiles a step, so
  /// the white tiles stand out on a small screen without shadows.
  static AppColors light({bool phone = false}) => AppColors(
    brightness: Brightness.light,
    canvas: const Color(0xFFFFFFFF),
    sidebar: Color(phone ? 0xFFE9E9EE : 0xFFF2F2F7),
    surfaceRaised: const Color(0xFFFFFFFF),
    surfaceOverlay: const Color(0xFFFFFFFF),
    fillHover: const Color(0x0D000000),
    fillPressed: const Color(0x1A000000),
    fillSelected: const Color(0x14000000),
    fillField: const Color(0x0F000000),
    separator: const Color(0x2E3C3C43),
    borderStrong: const Color(0xFF8A8A8E),
    textPrimary: const Color(0xFF1D1D1F),
    textSecondary: Color(phone ? 0xFF545458 : 0xFF636366),
    textPlaceholder: const Color(0xFF7A7A7E),
    textDanger: Color(phone ? 0xFFC40012 : 0xFFD70015),
    accent: _accent(0xFF0A6CFF, _white, 0xFF005CD6, 0xFF0A6CFF),
    accentText: Color(phone ? 0xFF0052C2 : 0xFF005CD6),
    focusRing: const Color(0xFF0A6CFF),
    shadow: const Color(0xFF000000),
    disabledOpacity: 0.4,
    dragSourceOpacity: 0.35,
    scrim: const Color(0x33000000),
    sidebarOverBackdrop: const Color(0x33FFFFFF),
    windowClose: const Color(0xFFC42B1C),
    windowClosePressed: const Color(0xFFC83C30),
    onWindowClose: const Color(_white),
    hues: {
      AppHue.red: _accent(0xFFDE2C22, _white, 0xFFD70015, 0xFFDE2C22),
      AppHue.orange: _accent(0xFFFF9500, _ink, 0xFFC93400, 0xFFC96A00),
      AppHue.yellow: _accent(0xFFFFCC00, _ink, 0xFFA05A00, 0xFFA87A00),
      AppHue.green: _accent(0xFF34C759, _ink, 0xFF1F7A35, 0xFF26963F),
      AppHue.mint: _accent(0xFF00C7BE, _ink, 0xFF0C817B, 0xFF0A8F88),
      AppHue.teal: _accent(0xFF30B0C7, _ink, 0xFF008299, 0xFF1E92A6),
      AppHue.cyan: _accent(0xFF32ADE6, _ink, 0xFF0071A4, 0xFF1883B5),
      AppHue.blue: _accent(0xFF0A6CFF, _white, 0xFF005CD6, 0xFF0A6CFF),
      AppHue.indigo: _accent(0xFF5856D6, _white, 0xFF5856D6, 0xFF5856D6),
      AppHue.purple: _accent(0xFF9447C8, _white, 0xFF8944AB, 0xFF9447C8),
      AppHue.pink: _accent(0xFFE0264B, _white, 0xFFD30F45, 0xFFE0264B),
      AppHue.brown: _accent(0xFF8E6E48, _white, 0xFF7F6545, 0xFF8E6E48),
      AppHue.graphite: _accent(0xFF5E5E63, _white, 0xFF5E5E63, 0xFF5E5E63),
    },
  );

  /// [phone] uses black behind content, as iOS does on phones: the greys of
  /// a desktop window look washed out there, and OLED pixels stay off.
  static AppColors dark({bool phone = false}) => AppColors(
    brightness: Brightness.dark,
    canvas: Color(phone ? 0xFF000000 : 0xFF1C1C1E),
    sidebar: Color(phone ? 0xFF000000 : 0xFF262628),
    surfaceRaised: Color(phone ? 0xFF1C1C1E : 0xFF323235),
    surfaceOverlay: Color(phone ? 0xFF1C1C1E : 0xFF2C2C2E),
    fillHover: const Color(0x0FFFFFFF),
    fillPressed: const Color(0x1FFFFFFF),
    fillSelected: const Color(0x1AFFFFFF),
    fillField: const Color(0x14FFFFFF),
    separator: const Color(0x99545458),
    borderStrong: const Color(0xFF8E8E93),
    textPrimary: const Color(0xFFF5F5F7),
    textSecondary: const Color(0xFFAEAEB2),
    textPlaceholder: const Color(0xFF8A8A8E),
    textDanger: const Color(0xFFFF6E66),
    accent: _accent(0xFF0A6CFF, _white, 0xFF5EADFF, 0xFF409CFF),
    accentText: const Color(0xFF5EADFF),
    focusRing: const Color(0xFF409CFF),
    shadow: const Color(0xFF000000),
    disabledOpacity: 0.4,
    dragSourceOpacity: 0.35,
    scrim: const Color(0x66000000),
    sidebarOverBackdrop: const Color(0x1A000000),
    windowClose: const Color(0xFFC42B1C),
    windowClosePressed: const Color(0xFFC83C30),
    onWindowClose: const Color(_white),
    hues: {
      AppHue.red: _accent(0xFFDE2C22, _white, 0xFFFF6E66, 0xFFFF6961),
      AppHue.orange: _accent(0xFFFF9F0A, _ink, 0xFFFFB340, 0xFFFF9F0A),
      AppHue.yellow: _accent(0xFFFFD60A, _ink, 0xFFFFD426, 0xFFFFD60A),
      AppHue.green: _accent(0xFF30D158, _ink, 0xFF30DB5B, 0xFF30D158),
      AppHue.mint: _accent(0xFF63E6E2, _ink, 0xFF66D4CF, 0xFF63E6E2),
      AppHue.teal: _accent(0xFF40C8E0, _ink, 0xFF5DE6FF, 0xFF40C8E0),
      AppHue.cyan: _accent(0xFF64D2FF, _ink, 0xFF70D7FF, 0xFF64D2FF),
      AppHue.blue: _accent(0xFF0A6CFF, _white, 0xFF5EADFF, 0xFF409CFF),
      AppHue.indigo: _accent(0xFF5856D6, _white, 0xFF7D7AFF, 0xFF7D7AFF),
      AppHue.purple: _accent(0xFF9447C8, _white, 0xFFDA8FFF, 0xFFDA8FFF),
      AppHue.pink: _accent(0xFFE0264B, _white, 0xFFFF6482, 0xFFFF6482),
      AppHue.brown: _accent(0xFF8E6E48, _white, 0xFFB59469, 0xFFB59469),
      AppHue.graphite: _accent(0xFF636366, _white, 0xFFAEAEB2, 0xFF8E8E93),
    },
  );

  static const int _white = 0xFFFFFFFF;
  static const int _ink = 0xFF1D1D1F;
  static const double _tintAlpha = 0.14;

  static AppAccent _accent(int fill, int onFill, int text, int control) =>
      AppAccent(
        fill: Color(fill),
        onFill: Color(onFill),
        text: Color(text),
        control: Color(control),
        tint: Color(control).withValues(alpha: _tintAlpha),
      );
}
