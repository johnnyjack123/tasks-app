import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import '../tokens/app_colors.dart';
import 'app_directional_drag.dart';

/// One button revealed by swiping a row.
@immutable
class AppSwipeAction {
  const AppSwipeAction({
    required this.label,
    required this.icon,
    required this.accent,
    required this.onPressed,
    this.semanticLabel,
  });

  /// Short, as it has to fit [AppMetrics.swipeActionWidth].
  final String label;
  final IconData icon;

  /// The button is [AppAccent.fill] with [AppAccent.onFill] on it.
  final AppAccent accent;
  final VoidCallback onPressed;

  /// Offered to screen readers as an action of the row; defaults to [label].
  final String? semanticLabel;
}

/// Reveals buttons behind a row when it is swiped sideways with touch, as in
/// iOS lists; a long swipe runs the outermost button right away.
///
/// [leading] buttons appear at the start edge when the row moves toward the
/// end, [trailing] ones at the end edge; the first leading and the last
/// trailing button are the outermost. One row in the app is open at a time:
/// it closes on a tap, when its list scrolls and when another one opens.
///
/// Without touch the child comes back unchanged, since there a drag moves
/// the row; every action should also be in the row's context menu.
class AppSwipeActions extends StatefulWidget {
  const AppSwipeActions({
    super.key,
    this.leading = const [],
    this.trailing = const [],
    this.enabled = true,
    this.preview,
    required this.child,
  });

  final List<AppSwipeAction> leading;
  final List<AppSwipeAction> trailing;

  /// Off while the row edits text, where a sideways drag selects it.
  final bool enabled;

  /// Holds the row this far aside (logical pixels, positive toward the
  /// end) without a finger, also without touch: for the design gallery.
  final double? preview;
  final Widget child;

  @override
  State<AppSwipeActions> createState() => _AppSwipeActionsState();
}

class _AppSwipeActionsState extends State<AppSwipeActions>
    with TickerProviderStateMixin {
  static _AppSwipeActionsState? _openRow;

  /// How far the row has moved, in logical pixels toward the end edge
  /// (positive) or the start edge (negative).
  late final AnimationController _offset;

  /// 0 to 1 as the outermost button grows over the others during a long
  /// swipe.
  late final AnimationController _commit;

  double _width = 0;
  bool _dragging = false;
  ScrollPosition? _scroll;

  bool get _committing =>
      _commit.status == AnimationStatus.forward ||
      _commit.status == AnimationStatus.completed;

  @override
  void initState() {
    super.initState();
    // Created here, not lazily: dispose() must not be the first to touch
    // them, since a ticker looks up the tree, which is gone by then.
    _offset = AnimationController.unbounded(vsync: this)
      ..addListener(_onOffsetChanged);
    _commit = AnimationController(vsync: this);
    _offset.value = widget.preview ?? 0;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scroll = Scrollable.maybeOf(context)?.position;
    if (scroll != _scroll) {
      _scroll?.isScrollingNotifier.removeListener(_onScroll);
      _scroll = scroll?..isScrollingNotifier.addListener(_onScroll);
    }
  }

  @override
  void didUpdateWidget(AppSwipeActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _offset.value != 0) _close();
  }

  @override
  void dispose() {
    if (_openRow == this) _openRow = null;
    _scroll?.isScrollingNotifier.removeListener(_onScroll);
    _offset.dispose();
    _commit.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll?.isScrollingNotifier.value ?? false) _close();
  }

  /// Only a finger opens a row, so a row that is still closing does not
  /// count as open and close the one being swiped.
  void _claim() {
    if (_openRow == this) return;
    final previous = _openRow;
    _openRow = this;
    previous?._close();
  }

  void _onOffsetChanged() {
    if (_offset.value == 0 && !_dragging && _openRow == this) _openRow = null;
  }

  double get _actionWidth => context.tokens.metrics.swipeActionWidth;

  List<AppSwipeAction> _side(double offset) =>
      offset > 0 ? widget.leading : widget.trailing;

  /// The button a long swipe toward [offset]'s side runs.
  AppSwipeAction? _outermost(double offset) {
    final side = _side(offset);
    if (side.isEmpty) return null;
    return offset > 0 ? side.first : side.last;
  }

  double _logical(double physical) =>
      Directionality.of(context) == TextDirection.rtl ? -physical : physical;

  void _onDragStart(DragStartDetails details) {
    _dragging = true;
    _offset.stop();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    var next = _offset.value + _logical(details.primaryDelta ?? 0);
    if (next > 0 && widget.leading.isEmpty ||
        next < 0 && widget.trailing.isEmpty) {
      next = 0;
    }
    if (next != 0) _claim();
    _offset.value = next.clamp(-_width, _width);
    _updateCommit();
  }

  void _updateCommit() {
    final metrics = context.tokens.metrics;
    final motion = context.tokens.motion;
    final committing = _offset.value.abs() > _width * metrics.fullSwipeFraction;
    if (committing == _committing) return;
    HapticFeedback.mediumImpact();
    if (committing) {
      _commit.animateTo(1, duration: motion.quick, curve: motion.standardCurve);
    } else {
      _commit.animateBack(
        0,
        duration: motion.quick,
        curve: motion.standardCurve,
      );
    }
  }

  void _onDragEnd(DragEndDetails details) {
    _dragging = false;
    final offset = _offset.value;
    if (offset == 0) return;
    if (_committing) {
      final action = _outermost(offset);
      _close();
      action?.onPressed();
      return;
    }
    final velocity = _logical(details.primaryVelocity ?? 0);
    final extent = _side(offset).length * _actionWidth;
    final bool open;
    if (velocity.abs() > kMinFlingVelocity) {
      // A fling decides by its direction: away from the middle opens.
      open = velocity.sign == offset.sign;
    } else {
      open = offset.abs() > extent / 2;
    }
    if (open) {
      _settle(offset.sign * extent);
    } else {
      _close();
    }
  }

  void _settle(double target) {
    final motion = context.tokens.motion;
    _offset.animateTo(
      target,
      duration: motion.standard,
      curve: motion.springCurve,
    );
  }

  void _close() {
    if (!mounted || widget.preview != null) return;
    final motion = context.tokens.motion;
    _commit.animateBack(0, duration: motion.exit, curve: motion.exitCurve);
    if (_offset.value == 0) return;
    _offset.animateTo(0, duration: motion.exit, curve: motion.exitCurve);
  }

  void _run(AppSwipeAction action) {
    _close();
    action.onPressed();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final preview = widget.preview != null;
    if ((!tokens.isTouchPlatform && !preview) ||
        (widget.leading.isEmpty && widget.trailing.isEmpty)) {
      return widget.child;
    }
    final gestures = widget.enabled && !preview;

    final content = AnimatedBuilder(
      animation: _offset,
      builder: (context, child) {
        final offset = _offset.value;
        return Transform.translate(
          offset: Offset(_logical(offset), 0),
          // The child keeps its place in the Stack either way, so its state
          // survives opening and closing.
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              child!,
              // An open row takes the next tap to close, so the tap does
              // not also select or edit it.
              if (offset != 0 || _dragging)
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _close,
                  ),
                ),
            ],
          ),
        );
      },
      child: widget.child,
    );

    return Semantics(
      customSemanticsActions: {
        for (final action in [...widget.leading, ...widget.trailing])
          CustomSemanticsAction(label: action.semanticLabel ?? action.label):
              action.onPressed,
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          _width = constraints.maxWidth;
          return AppDirectionalDrag(
            enabled: gestures,
            // A closed row leaves a swipe toward a side without buttons to
            // what is behind it, such as the page turning back.
            accepts: (toEnd) =>
                _offset.value != 0 ||
                (toEnd > 0 ? widget.leading : widget.trailing).isNotEmpty,
            onStart: _onDragStart,
            onUpdate: _onDragUpdate,
            onEnd: _onDragEnd,
            child: ClipRect(
              child: Stack(
                fit: StackFit.passthrough,
                children: [
                  Positioned.fill(
                    child: ExcludeSemantics(
                      child: AnimatedBuilder(
                        animation: Listenable.merge([_offset, _commit]),
                        builder: (context, _) => _buttons(context),
                      ),
                    ),
                  ),
                  content,
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// The buttons in the gap the row leaves; while it moves they share the
  /// gap evenly, and during a long swipe the outermost one takes it over.
  Widget _buttons(BuildContext context) {
    final offset = _offset.value;
    if (offset == 0) return const SizedBox.shrink();
    final side = _side(offset);
    if (side.isEmpty) return const SizedBox.shrink();
    final leading = offset > 0;
    final gap = offset.abs();
    final outermost = leading ? 0 : side.length - 1;
    final commit = _commit.value;

    return Align(
      alignment: leading
          ? AlignmentDirectional.centerStart
          : AlignmentDirectional.centerEnd,
      child: SizedBox(
        width: gap,
        child: Row(
          children: [
            for (final (index, action) in side.indexed)
              SizedBox(
                width: lerpDouble(
                  gap / side.length,
                  index == outermost ? gap : 0,
                  commit,
                ),
                child: _SwipeButton(
                  action: action,
                  // The label hugs the row's edge, so it travels with it.
                  alignment: leading
                      ? AlignmentDirectional.centerEnd
                      : AlignmentDirectional.centerStart,
                  onPressed: () => _run(action),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SwipeButton extends StatelessWidget {
  const _SwipeButton({
    required this.action,
    required this.alignment,
    required this.onPressed,
  });

  final AppSwipeAction action;
  final AlignmentGeometry alignment;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final width = tokens.metrics.swipeActionWidth;
    final foreground = action.accent.onFill;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onPressed,
      child: ColoredBox(
        color: action.accent.fill,
        child: ClipRect(
          child: OverflowBox(
            minWidth: width,
            maxWidth: width,
            alignment: alignment,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: tokens.spacing.xxs),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    action.icon,
                    size: tokens.metrics.iconSize,
                    color: foreground,
                  ),
                  SizedBox(height: tokens.spacing.xxs),
                  Text(
                    action.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: tokens.typography.caption.copyWith(
                      color: foreground,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
