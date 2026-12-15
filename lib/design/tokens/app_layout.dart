/// Density-dependent spacing and sizing, plus the radius scale.
library;

import 'package:flutter/foundation.dart';

/// How tightly the UI is packed. Affects spacing and control sizes, never type.
enum AppDensity { comfortable, compact }

/// Corner style of the theme.
enum AppShape { rounded, subtle }

/// Spacing scale. Every gap and padding in the UI is one of these steps.
@immutable
class AppSpacing {
  const AppSpacing({
    required this.xxs,
    required this.xs,
    required this.sm,
    required this.md,
    required this.lg,
    required this.xl,
    required this.xxl,
  });

  final double xxs;
  final double xs;
  final double sm;
  final double md;
  final double lg;
  final double xl;
  final double xxl;

  static const comfortable = AppSpacing(
    xxs: 2,
    xs: 4,
    sm: 8,
    md: 12,
    lg: 16,
    xl: 24,
    xxl: 32,
  );

  static const compact = AppSpacing(
    xxs: 2,
    xs: 3,
    sm: 6,
    md: 10,
    lg: 12,
    xl: 20,
    xxl: 28,
  );

  static AppSpacing of(AppDensity density) =>
      density == AppDensity.compact ? compact : comfortable;
}

/// Fixed sizes of recurring elements.
@immutable
class AppMetrics {
  const AppMetrics({
    required this.sidebarWidth,
    required this.sidebarItemHeight,
    required this.taskRowMinHeight,
    required this.toolbarHeight,
    required this.controlHeight,
    required this.checkSize,
    required this.checkRingWidth,
    required this.checkDotFraction,
    required this.badgeSmall,
    required this.badgeMedium,
    required this.glyphSmall,
    required this.glyphMedium,
    required this.iconSize,
    required this.emptyStateIconSize,
    required this.inspectorWidth,
    required this.menuMinWidth,
    required this.menuItemHeight,
    required this.calendarCellSize,
    required this.disclosureSize,
    required this.attachmentPreviewHeight,
  });

  final double sidebarWidth;
  final double sidebarItemHeight;
  final double taskRowMinHeight;
  final double toolbarHeight;

  /// Height of icon buttons and single-line inputs.
  final double controlHeight;

  final double checkSize;
  final double checkRingWidth;

  /// Diameter of the inner "done" dot relative to [checkSize].
  final double checkDotFraction;

  final double badgeSmall;
  final double badgeMedium;

  /// Glyph size inside [badgeSmall] and [badgeMedium].
  final double glyphSmall;
  final double glyphMedium;

  /// Standalone icons such as toolbar buttons.
  final double iconSize;
  final double emptyStateIconSize;

  /// Width of the floating task-details panel.
  final double inspectorWidth;

  final double menuMinWidth;
  final double menuItemHeight;

  /// Day cells of the date picker.
  final double calendarCellSize;

  /// Chevron that expands and collapses subtasks.
  final double disclosureSize;

  /// Tallest an image preview in a task's details gets.
  final double attachmentPreviewHeight;

  /// Thickness of separators and outline borders.
  double get hairline => 1;

  double get focusRingWidth => 2;

  /// Gap between a control's edge and its focus ring.
  double get focusRingGap => 2;

  /// Minimum hit target on touch platforms (Apple HIG and WCAG 2.5.5).
  double get minTouchTarget => 44;

  /// How far a row is swiped before it opens its details when let go, where
  /// no page follows the finger.
  double get swipeOpenDistance => 84;

  /// Share of a floating panel's width beyond which a swipe pushes it off
  /// when let go, instead of letting it spring back.
  double get swipeDismissFraction => 0.55;

  /// How far, as a share of its width, the page behind moves while the one
  /// in front turns over it; less than the front page, for depth, as iOS.
  double get pageTurnParallax => 0.3;

  /// Below this window width the sidebar and content are shown one at a time.
  double get narrowLayoutBreakpoint => 680;

  /// Stroke of the line that shows where a dragged item will land.
  double get dropIndicatorThickness => 2;

  /// Diameter of the ring at the start of the drop indicator.
  double get dropIndicatorDot => 7;

  /// Widest the floating copy of a dragged row gets; narrower than the row,
  /// so the gap it would land in stays visible next to it.
  double get dragPreviewMaxWidth => 300;

  /// Line drawn through the title of a completed task.
  double get strikethroughThickness => 1.5;

  /// Distance from a scroll edge at which dragging starts auto-scrolling.
  double get autoScrollEdge => 56;

  /// Auto-scroll speed at the very edge, in logical pixels per frame.
  double get autoScrollMaxSpeed => 18;

  double get toastMaxWidth => 440;

  /// The round "new" button floating over a phone's list, and its glyph.
  double get fabSize => 58;
  double get fabGlyph => 28;

  /// Widest a page's grouped content gets; wider windows centre it.
  double get pageMaxWidth => 640;

  /// The bar at the top of a sheet that shows it can be dragged away.
  double get grabberWidth => 36;
  double get grabberHeight => 5;

  /// How far, as a share of its height, a sheet must be dragged down to go.
  double get sheetDismissFraction => 0.3;

  /// Window caption buttons (minimize, maximize, close), sized like
  /// Windows 11's so they sit where users expect them.
  double get captionButtonWidth => 46;
  double get captionHeight => 32;
  double get captionGlyphSize => 10;

  /// Narrowest task list next to a docked details panel; below it the panel
  /// floats over the list instead.
  double get inspectorDockMinContent => 420;

  static const comfortable = AppMetrics(
    sidebarWidth: 268,
    sidebarItemHeight: 34,
    taskRowMinHeight: 44,
    toolbarHeight: 52,
    controlHeight: 30,
    checkSize: 20,
    checkRingWidth: 1.5,
    checkDotFraction: 0.6,
    badgeSmall: 24,
    badgeMedium: 30,
    glyphSmall: 13,
    glyphMedium: 16,
    iconSize: 17,
    emptyStateIconSize: 40,
    inspectorWidth: 340,
    menuMinWidth: 220,
    menuItemHeight: 28,
    calendarCellSize: 32,
    disclosureSize: 12,
    attachmentPreviewHeight: 180,
  );

  static const compact = AppMetrics(
    sidebarWidth: 240,
    sidebarItemHeight: 28,
    taskRowMinHeight: 36,
    toolbarHeight: 44,
    controlHeight: 26,
    checkSize: 18,
    checkRingWidth: 1.5,
    checkDotFraction: 0.6,
    badgeSmall: 22,
    badgeMedium: 26,
    glyphSmall: 12,
    glyphMedium: 14,
    iconSize: 15,
    emptyStateIconSize: 34,
    inspectorWidth: 304,
    menuMinWidth: 200,
    menuItemHeight: 24,
    calendarCellSize: 28,
    disclosureSize: 11,
    attachmentPreviewHeight: 140,
  );

  /// Sizes for touch screens, held at arm's length: a finger-sized check
  /// circle and badges that grow with the larger type on phones.
  static const comfortableTouch = AppMetrics(
    sidebarWidth: 304,
    sidebarItemHeight: 46,
    taskRowMinHeight: 48,
    toolbarHeight: 56,
    controlHeight: 36,
    checkSize: 24,
    checkRingWidth: 1.75,
    checkDotFraction: 0.6,
    badgeSmall: 30,
    badgeMedium: 36,
    glyphSmall: 16,
    glyphMedium: 19,
    iconSize: 21,
    emptyStateIconSize: 48,
    inspectorWidth: 340,
    menuMinWidth: 240,
    menuItemHeight: 44,
    calendarCellSize: 40,
    disclosureSize: 14,
    attachmentPreviewHeight: 200,
  );

  static const compactTouch = AppMetrics(
    sidebarWidth: 276,
    sidebarItemHeight: 40,
    taskRowMinHeight: 44,
    toolbarHeight: 52,
    controlHeight: 32,
    checkSize: 22,
    checkRingWidth: 1.75,
    checkDotFraction: 0.6,
    badgeSmall: 28,
    badgeMedium: 32,
    glyphSmall: 15,
    glyphMedium: 17,
    iconSize: 19,
    emptyStateIconSize: 42,
    inspectorWidth: 304,
    menuMinWidth: 220,
    menuItemHeight: 40,
    calendarCellSize: 36,
    disclosureSize: 13,
    attachmentPreviewHeight: 160,
  );

  static AppMetrics of(AppDensity density, {bool touch = false}) =>
      switch ((density, touch)) {
        (AppDensity.compact, false) => compact,
        (AppDensity.comfortable, false) => comfortable,
        (AppDensity.compact, true) => compactTouch,
        (AppDensity.comfortable, true) => comfortableTouch,
      };
}

/// Corner radius scale.
@immutable
class AppRadii {
  const AppRadii({
    required this.xs,
    required this.sm,
    required this.md,
    required this.lg,
    required this.xl,
  });

  final double xs;
  final double sm;
  final double md;
  final double lg;
  final double xl;

  /// Fully rounded ends, independent of the shape axis.
  double get pill => 999;

  static const rounded = AppRadii(xs: 4, sm: 6, md: 8, lg: 12, xl: 16);
  static const subtle = AppRadii(xs: 2, sm: 4, md: 5, lg: 7, xl: 9);

  static AppRadii of(AppShape shape) =>
      shape == AppShape.subtle ? subtle : rounded;
}
