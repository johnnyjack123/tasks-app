import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';

import '../tokens/app_colors.dart';
import '../tokens/app_elevation.dart';
import '../tokens/app_backdrop.dart';
import '../tokens/app_glass.dart';
import '../tokens/app_layout.dart';
import '../tokens/app_motion.dart';
import '../tokens/app_typography.dart';

/// What floating surfaces (menus, toasts, panels, toolbars) are made of.
enum AppMaterial {
  /// Opaque fills.
  solid,

  /// Liquid Glass: blurred, edge-refracting, translucent.
  glass,
}

/// What the window background behind the sidebar is.
enum AppWindowBackdrop {
  /// The sidebar colour.
  solid,

  /// Mica: the blurred desktop wallpaper, tinted to the theme. Falls back to
  /// [solid] where the wallpaper cannot be read.
  system,
}

/// The user-adjustable axes of a theme, apart from light/dark.
@immutable
class AppThemeConfig {
  const AppThemeConfig({
    this.density = AppDensity.comfortable,
    this.separation = AppSeparation.shadow,
    this.shape = AppShape.rounded,
    this.material = AppMaterial.solid,
    this.backdrop = AppWindowBackdrop.solid,
  });

  final AppDensity density;
  final AppSeparation separation;
  final AppShape shape;
  final AppMaterial material;
  final AppWindowBackdrop backdrop;

  AppThemeConfig copyWith({
    AppDensity? density,
    AppSeparation? separation,
    AppShape? shape,
    AppMaterial? material,
    AppWindowBackdrop? backdrop,
  }) {
    return AppThemeConfig(
      density: density ?? this.density,
      separation: separation ?? this.separation,
      shape: shape ?? this.shape,
      material: material ?? this.material,
      backdrop: backdrop ?? this.backdrop,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AppThemeConfig &&
      other.density == density &&
      other.separation == separation &&
      other.shape == shape &&
      other.material == material &&
      other.backdrop == backdrop;

  @override
  int get hashCode =>
      Object.hash(density, separation, shape, material, backdrop);
}

/// All design tokens of one resolved theme.
@immutable
class AppThemeData {
  const AppThemeData._({
    required this.platform,
    required this.config,
    required this.reduceMotion,
    required this.colors,
    required this.typography,
    required this.spacing,
    required this.metrics,
    required this.radii,
    required this.motion,
    required this.elevation,
    required this.glass,
    required this.backdrop,
  });

  /// Resolves the tokens for one combination of theme inputs.
  ///
  /// [reduceMotion] should come from the platform accessibility setting
  /// ([MediaQuery.disableAnimationsOf]), never only from an in-app toggle.
  factory AppThemeData.resolve({
    required Brightness brightness,
    required TargetPlatform platform,
    AppThemeConfig config = const AppThemeConfig(),
    bool reduceMotion = false,
  }) {
    final touch = isTouch(platform);
    final colors = brightness == Brightness.dark
        ? AppColors.dark(phone: touch)
        : AppColors.light(phone: touch);
    return AppThemeData._(
      platform: platform,
      config: config,
      reduceMotion: reduceMotion,
      colors: colors,
      typography: AppTypography.forPlatform(platform),
      spacing: AppSpacing.of(config.density),
      metrics: AppMetrics.of(config.density, touch: touch),
      radii: AppRadii.of(config.shape),
      motion: reduceMotion ? AppMotion.reduced : AppMotion.standardMotion,
      elevation: AppElevation.resolve(config.separation, colors),
      glass: AppGlass.of(brightness),
      backdrop: AppBackdrop.of(brightness),
    );
  }

  final TargetPlatform platform;
  final AppThemeConfig config;
  final bool reduceMotion;

  final AppColors colors;
  final AppTypography typography;
  final AppSpacing spacing;
  final AppMetrics metrics;
  final AppRadii radii;
  final AppMotion motion;
  final AppElevation elevation;
  final AppGlass glass;
  final AppBackdrop backdrop;

  bool get isGlass => config.material == AppMaterial.glass;

  /// The Mica-style wallpaper backdrop shows behind the sidebar.
  bool get hasSystemBackdrop => config.backdrop == AppWindowBackdrop.system;

  Brightness get brightness => colors.brightness;

  /// Whether controls need enlarged hit targets.
  bool get isTouchPlatform => isTouch(platform);

  /// Touch platforms get larger type and controls and their own greys.
  static bool isTouch(TargetPlatform platform) =>
      platform == TargetPlatform.iOS ||
      platform == TargetPlatform.android ||
      platform == TargetPlatform.fuchsia;

  /// The same tokens expressed for Flutter's Cupertino widgets, so reused
  /// widgets such as [CupertinoTextField] match the rest of the UI.
  CupertinoThemeData toCupertino() {
    return CupertinoThemeData(
      brightness: brightness,
      primaryColor: colors.accent.fill,
      primaryContrastingColor: colors.accent.onFill,
      scaffoldBackgroundColor: colors.canvas,
      barBackgroundColor: colors.sidebar,
      textTheme: CupertinoTextThemeData(
        primaryColor: colors.accentText,
        textStyle: typography.body.copyWith(color: colors.textPrimary),
      ),
    );
  }

  // Equality is defined by the inputs: tokens are derived deterministically,
  // and this lets AppTheme skip rebuilding dependents when nothing changed.
  @override
  bool operator ==(Object other) =>
      other is AppThemeData &&
      other.brightness == brightness &&
      other.platform == platform &&
      other.config == config &&
      other.reduceMotion == reduceMotion;

  @override
  int get hashCode => Object.hash(brightness, platform, config, reduceMotion);
}

/// Provides [AppThemeData] to descendants.
class AppTheme extends InheritedWidget {
  const AppTheme({super.key, required this.data, required super.child});

  final AppThemeData data;

  static AppThemeData of(BuildContext context) {
    final theme = context.dependOnInheritedWidgetOfExactType<AppTheme>();
    assert(theme != null, 'No AppTheme above this widget.');
    return theme!.data;
  }

  @override
  bool updateShouldNotify(AppTheme oldWidget) => data != oldWidget.data;
}

/// Short access to the current tokens: `context.tokens.colors.canvas`.
extension AppThemeContext on BuildContext {
  AppThemeData get tokens => AppTheme.of(this);
}

/// Applies [data] to a subtree: design tokens, Cupertino theme, default text
/// and icon styles.
class AppThemeScope extends StatelessWidget {
  const AppThemeScope({super.key, required this.data, required this.child});

  final AppThemeData data;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AppTheme(
      data: data,
      child: CupertinoTheme(
        data: data.toCupertino(),
        child: DefaultTextStyle(
          style: data.typography.body.copyWith(color: data.colors.textPrimary),
          child: IconTheme(
            data: IconThemeData(
              color: data.colors.textSecondary,
              size: data.metrics.iconSize,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Light/dark preference of the user.
enum AppThemeMode { system, light, dark }

/// Holds the user's theme preferences.
class ThemeController extends ChangeNotifier {
  ThemeController({
    this._mode = AppThemeMode.system,
    this._config = const AppThemeConfig(),
  });

  AppThemeMode _mode;
  AppThemeConfig _config;

  AppThemeMode get mode => _mode;
  AppThemeConfig get config => _config;

  set mode(AppThemeMode value) {
    if (value == _mode) return;
    _mode = value;
    notifyListeners();
  }

  set config(AppThemeConfig value) {
    if (value == _config) return;
    _config = value;
    notifyListeners();
  }

  /// Changes both with a single notification.
  void update({required AppThemeMode mode, required AppThemeConfig config}) {
    if (mode == _mode && config == _config) return;
    _mode = mode;
    _config = config;
    notifyListeners();
  }
}

/// Resolves the theme from [controller] and the platform settings, and
/// applies it below.
class AppThemeHost extends StatelessWidget {
  const AppThemeHost({
    super.key,
    required this.controller,
    required this.child,
    this.systemBackdropAvailable = false,
  });

  final ThemeController controller;
  final Widget child;

  /// Whether the window can show the wallpaper backdrop (Mica); without it
  /// the preference is ignored so the sidebar stays opaque.
  final bool systemBackdropAvailable;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final brightness = switch (controller.mode) {
          AppThemeMode.system => MediaQuery.platformBrightnessOf(context),
          AppThemeMode.light => Brightness.light,
          AppThemeMode.dark => Brightness.dark,
        };
        final data = AppThemeData.resolve(
          brightness: brightness,
          platform: defaultTargetPlatform,
          config: systemBackdropAvailable
              ? controller.config
              : controller.config.copyWith(backdrop: AppWindowBackdrop.solid),
          reduceMotion: MediaQuery.disableAnimationsOf(context),
        );
        return AppThemeScope(data: data, child: child);
      },
    );
  }
}
