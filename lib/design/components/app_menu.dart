import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import 'app_pressable.dart';
import 'app_structure.dart';
import 'app_surface.dart';

/// One row of an [AppMenu].
sealed class AppMenuEntry {
  const AppMenuEntry();
}

final class AppMenuItem extends AppMenuEntry {
  const AppMenuItem({
    required this.label,
    required this.onSelected,
    this.icon,
    this.leading,
    this.destructive = false,
    this.enabled = true,
    this.shortcut,
  });

  final String label;
  final VoidCallback onSelected;
  final IconData? icon;

  /// Custom leading widget, e.g. a list colour badge; wins over [icon].
  final Widget? leading;
  final bool destructive;
  final bool enabled;

  /// Display-only shortcut hint, e.g. "Strg+I".
  final String? shortcut;
}

final class AppMenuSeparator extends AppMenuEntry {
  const AppMenuSeparator();
}

final class AppMenuSectionLabel extends AppMenuEntry {
  const AppMenuSectionLabel(this.label);
  final String label;
}

/// Opens a menu with its top-left corner at the global [position], flipped
/// to stay on screen.
void showAppMenu({
  required BuildContext context,
  required Offset position,
  required List<AppMenuEntry> entries,
}) {
  if (entries.isEmpty) return;
  final overlay = Overlay.of(context, rootOverlay: true);
  final theme = AppTheme.of(context);
  final overlayBox = overlay.context.findRenderObject()! as RenderBox;
  final anchor = overlayBox.globalToLocal(position);

  late final OverlayEntry entry;
  var closed = false;
  void close() {
    if (closed) return;
    closed = true;
    entry.remove();
    entry.dispose();
  }

  entry = OverlayEntry(
    builder: (_) => AppThemeScope(
      data: theme,
      child: _MenuOverlay(anchor: anchor, entries: entries, onClose: close),
    ),
  );
  overlay.insert(entry);
}

/// Opens a menu just below the widget that owns [context].
void showAppMenuBelow(BuildContext context, List<AppMenuEntry> entries) {
  final box = context.findRenderObject()! as RenderBox;
  final gap = context.tokens.spacing.xs;
  showAppMenu(
    context: context,
    position: box.localToGlobal(Offset(0, box.size.height + gap)),
    entries: entries,
  );
}

/// Shows a context menu on right-click, and on a long press with touch.
class AppContextMenuRegion extends StatelessWidget {
  const AppContextMenuRegion({
    super.key,
    required this.entries,
    required this.child,
    this.onOpen,
    this.longPress = true,
  });

  /// Built lazily when the menu opens, so it reflects the current state.
  final List<AppMenuEntry> Function() entries;
  final Widget child;

  /// Called before the menu opens, e.g. to select the clicked row.
  final VoidCallback? onOpen;

  /// Whether a long press with touch opens the menu. Off where an
  /// [AppDraggable] already owns the long press and opens the menu through
  /// its `onHeld`, via [open].
  final bool longPress;

  /// Opens the menu at the global [position].
  void open(BuildContext context, Offset position) {
    onOpen?.call();
    showAppMenu(context: context, position: position, entries: entries());
  }

  @override
  Widget build(BuildContext context) {
    final touch = longPress && context.tokens.isTouchPlatform;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onSecondaryTapUp: (details) => open(context, details.globalPosition),
      onLongPressStart: touch
          ? (details) => open(context, details.globalPosition)
          : null,
      child: child,
    );
  }
}

class _MenuOverlay extends StatelessWidget {
  const _MenuOverlay({
    required this.anchor,
    required this.entries,
    required this.onClose,
  });

  final Offset anchor;
  final List<AppMenuEntry> entries;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final motion = tokens.motion;

    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
        SingleActivator(LogicalKeyboardKey.arrowDown): NextFocusIntent(),
        SingleActivator(LogicalKeyboardKey.arrowUp): PreviousFocusIntent(),
      },
      child: Actions(
        actions: {
          DismissIntent: CallbackAction<DismissIntent>(
            onInvoke: (_) {
              onClose();
              return null;
            },
          ),
        },
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onClose,
                onSecondaryTap: onClose,
              ),
            ),
            CustomSingleChildLayout(
              delegate: _MenuLayout(anchor: anchor, margin: tokens.spacing.sm),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: motion.quick,
                curve: motion.enterCurve,
                builder: (context, t, child) => Opacity(
                  opacity: t,
                  child: Transform.scale(
                    scale: lerpDouble(motion.popoverEnterScale, 1, t),
                    alignment: Alignment.topLeft,
                    child: child,
                  ),
                ),
                child: FocusScope(
                  autofocus: true,
                  child: AppMenuPanel(entries: entries, onClose: onClose),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuLayout extends SingleChildLayoutDelegate {
  _MenuLayout({required this.anchor, required this.margin});

  final Offset anchor;
  final double margin;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    return BoxConstraints.loose(
      Size(
        math.max(0, constraints.maxWidth - 2 * margin),
        math.max(0, constraints.maxHeight - 2 * margin),
      ),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    var x = anchor.dx;
    var y = anchor.dy;
    if (x + childSize.width > size.width - margin) {
      x = math.max(margin, anchor.dx - childSize.width);
    }
    if (y + childSize.height > size.height - margin) {
      y = math.max(margin, size.height - margin - childSize.height);
    }
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_MenuLayout oldDelegate) =>
      oldDelegate.anchor != anchor || oldDelegate.margin != margin;
}

/// The panel of a menu without positioning; [showAppMenu] places it, the
/// design gallery shows it inline.
class AppMenuPanel extends StatelessWidget {
  const AppMenuPanel({
    super.key,
    required this.entries,
    required this.onClose,
    this.autofocus = true,
  });

  final List<AppMenuEntry> entries;
  final VoidCallback onClose;

  /// Focuses the first item, so arrow keys work right after opening.
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final spacing = tokens.spacing;

    return ConstrainedBox(
      constraints: BoxConstraints(minWidth: tokens.metrics.menuMinWidth),
      child: IntrinsicWidth(
        child: AppSurface(
          level: AppSurfaceLevel.overlay,
          borderRadius: BorderRadius.circular(tokens.radii.md),
          padding: EdgeInsets.all(spacing.xs),
          child: SingleChildScrollView(
            child: FocusTraversalGroup(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, entry) in entries.indexed)
                    switch (entry) {
                      AppMenuItem() => _MenuItemView(
                        item: entry,
                        autofocus:
                            index ==
                            entries.indexWhere((e) => e is AppMenuItem),
                        onClose: onClose,
                      ),
                      AppMenuSeparator() => Padding(
                        padding: EdgeInsets.symmetric(vertical: spacing.xs),
                        child: const AppDivider(),
                      ),
                      AppMenuSectionLabel(:final label) => Padding(
                        padding: EdgeInsets.fromLTRB(
                          spacing.sm,
                          spacing.xs,
                          spacing.sm,
                          spacing.xxs,
                        ),
                        child: Text(
                          label,
                          style: tokens.typography.captionEmphasis.copyWith(
                            color: tokens.colors.textSecondary,
                          ),
                        ),
                      ),
                    },
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuItemView extends StatelessWidget {
  const _MenuItemView({
    required this.item,
    required this.autofocus,
    required this.onClose,
  });

  final AppMenuItem item;
  final bool autofocus;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;

    return AppPressable(
      onPressed: item.enabled
          ? () {
              onClose();
              item.onSelected();
            }
          : null,
      autofocus: autofocus,
      showFocusRing: false,
      enlargeHitTarget: false,
      focusRingRadius: BorderRadius.circular(tokens.radii.sm),
      builder: (context, state) {
        // macOS highlights the active menu row with the accent colour, for
        // both pointer hover and keyboard focus.
        final highlighted = state.hovered || state.focused;
        final foreground = highlighted
            ? colors.accent.onFill
            : item.destructive
            ? colors.textDanger
            : colors.textPrimary;
        final leading = item.leading;
        return Opacity(
          opacity: state.enabled ? 1 : colors.disabledOpacity,
          child: Container(
            constraints: BoxConstraints(
              minHeight: tokens.isTouchPlatform
                  ? tokens.metrics.minTouchTarget
                  : tokens.metrics.menuItemHeight,
            ),
            padding: EdgeInsets.symmetric(horizontal: spacing.sm),
            decoration: BoxDecoration(
              color: highlighted ? colors.accent.fill : null,
              borderRadius: BorderRadius.circular(tokens.radii.sm),
            ),
            child: Row(
              children: [
                if (leading != null) ...[
                  leading,
                  SizedBox(width: spacing.sm),
                ] else if (item.icon != null) ...[
                  Icon(
                    item.icon,
                    size: tokens.metrics.iconSize,
                    color: foreground,
                  ),
                  SizedBox(width: spacing.sm),
                ],
                Expanded(
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.typography.body.copyWith(color: foreground),
                  ),
                ),
                if (item.shortcut case final shortcut?) ...[
                  SizedBox(width: spacing.lg),
                  Text(
                    shortcut,
                    style: tokens.typography.caption.copyWith(
                      color: highlighted
                          ? colors.accent.onFill
                          : colors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
