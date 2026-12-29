import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import 'app_link_text.dart';
import 'app_pickers.dart';
import 'app_pressable.dart';
import 'app_surface.dart';

/// Type size of an [AppInlineTextField].
enum AppInlineTextVariant { body, title, largeTitle }

/// Borderless input that blends into a row, for creating and renaming items
/// in place.
///
/// Built on [CupertinoTextField] so selection handles, context menus and IME
/// behave natively.
class AppInlineTextField extends StatelessWidget {
  const AppInlineTextField({
    super.key,
    required this.controller,
    this.focusNode,
    this.placeholder,
    this.onSubmitted,
    this.onTapOutside,
    this.autofocus = false,
    this.variant = AppInlineTextVariant.body,
    this.color,
    this.onChanged,
    this.wrap = false,
    this.links = false,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String? placeholder;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final TapRegionCallback? onTapOutside;
  final bool autofocus;
  final AppInlineTextVariant variant;

  /// Lets web addresses in the text open on a tap while the field is not
  /// being edited, see [AppLinkOverlay]; needs a [focusNode].
  final bool links;

  /// Text colour; defaults to the primary text colour.
  final Color? color;

  /// Wraps long text onto further lines instead of scrolling sideways.
  /// Enter still submits: line breaks are not part of a title.
  final bool wrap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final base = switch (variant) {
      AppInlineTextVariant.body => tokens.typography.body,
      AppInlineTextVariant.title => tokens.typography.title,
      AppInlineTextVariant.largeTitle => tokens.typography.largeTitle,
    };

    final style = base.copyWith(color: color ?? colors.textPrimary);
    Widget field(bool hideText) => CupertinoTextField.borderless(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      placeholder: placeholder,
      padding: EdgeInsets.zero,
      maxLines: wrap ? null : 1,
      style: hideText ? style.copyWith(color: const Color(0x00000000)) : style,
      placeholderStyle: base.copyWith(color: colors.textPlaceholder),
      cursorColor: colors.accent.fill,
      textInputAction: TextInputAction.done,
      // Titles start sentences; phone keyboards follow this, desktops
      // ignore it.
      textCapitalization: TextCapitalization.sentences,
      onSubmitted: onSubmitted,
      onChanged: onChanged,
      onTapOutside: onTapOutside,
    );
    final node = focusNode;
    assert(!links || node != null, 'Links need a focus node.');
    if (!links || node == null) return field(false);
    return AppLinkOverlay(
      controller: controller,
      node: node,
      style: style,
      padding: EdgeInsets.zero,
      maxLines: wrap ? null : 1,
      field: field,
    );
  }
}

/// Rounded search input with a magnifier and clear button.
///
/// Shows the focus ring while it has focus, like macOS search fields.
class AppSearchField extends StatelessWidget {
  const AppSearchField({
    super.key,
    required this.controller,
    required this.placeholder,
    this.focusNode,
    this.onChanged,
  });

  final TextEditingController controller;
  final String placeholder;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final radius = BorderRadius.circular(tokens.radii.md);

    return _FieldFocusRing(
      focusNode: focusNode,
      borderRadius: radius,
      builder: (context, node) => SizedBox(
        height: tokens.metrics.controlHeight,
        child: CupertinoSearchTextField(
          controller: controller,
          focusNode: node,
          onChanged: onChanged,
          placeholder: placeholder,
          style: tokens.typography.body.copyWith(color: colors.textPrimary),
          placeholderStyle: tokens.typography.body.copyWith(
            color: colors.textPlaceholder,
          ),
          backgroundColor: colors.fillField,
          borderRadius: radius,
          itemColor: colors.textSecondary,
          itemSize: tokens.metrics.iconSize,
          cursorColor: colors.accent.fill,
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: spacing.xs,
            vertical: spacing.xs,
          ),
          prefixInsets: EdgeInsetsDirectional.only(start: spacing.sm),
          suffixInsets: EdgeInsetsDirectional.only(end: spacing.xs),
        ),
      ),
    );
  }
}

/// Multi-line input on a filled background, e.g. for task notes.
class AppTextArea extends StatelessWidget {
  const AppTextArea({
    super.key,
    required this.controller,
    this.placeholder,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.minLines = 3,
    this.maxLines,
    this.autofocus = false,
    this.links = false,
  });

  final TextEditingController controller;
  final String? placeholder;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final int minLines;

  /// Null grows without limit; 1 makes a single-line field where Enter submits.
  final int? maxLines;
  final bool autofocus;

  /// See [AppInlineTextField.links].
  final bool links;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final radius = BorderRadius.circular(tokens.radii.md);

    final style = tokens.typography.body.copyWith(color: colors.textPrimary);
    final padding = EdgeInsets.all(tokens.spacing.sm);
    return _FieldFocusRing(
      focusNode: focusNode,
      borderRadius: radius,
      builder: (context, node) {
        Widget field(bool hideText) => CupertinoTextField(
          controller: controller,
          focusNode: node,
          placeholder: placeholder,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          autofocus: autofocus,
          minLines: minLines,
          maxLines: maxLines,
          keyboardType: maxLines == 1
              ? TextInputType.text
              : TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          padding: padding,
          decoration: BoxDecoration(
            color: colors.fillField,
            borderRadius: radius,
          ),
          style: hideText
              ? style.copyWith(color: const Color(0x00000000))
              : style,
          placeholderStyle: tokens.typography.body.copyWith(
            color: colors.textPlaceholder,
          ),
          cursorColor: colors.accent.fill,
        );
        if (!links) return field(false);
        return AppLinkOverlay(
          controller: controller,
          node: node,
          style: style,
          padding: padding,
          maxLines: maxLines,
          field: field,
        );
      },
    );
  }
}

/// Single-line input with its label above it, for forms.
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.controller,
    required this.label,
    this.placeholder,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.obscureText = false,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.enabled = true,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String label;
  final String? placeholder;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// Hides what is typed, for passwords; also turns off suggestions, which
  /// would remember it.
  final bool obscureText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final bool enabled;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final typography = tokens.typography;
    final radius = BorderRadius.circular(tokens.radii.md);
    final plain = obscureText || keyboardType == TextInputType.url;

    final field = _FieldFocusRing(
      focusNode: focusNode,
      borderRadius: radius,
      builder: (context, node) => CupertinoTextField(
        controller: controller,
        focusNode: node,
        placeholder: placeholder,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        autofocus: autofocus,
        enabled: enabled,
        obscureText: obscureText,
        autocorrect: !plain,
        enableSuggestions: !plain,
        textCapitalization: plain
            ? TextCapitalization.none
            : TextCapitalization.sentences,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        autofillHints: autofillHints,
        maxLines: 1,
        padding: EdgeInsets.all(tokens.spacing.sm),
        decoration: BoxDecoration(
          color: colors.fillField,
          borderRadius: radius,
        ),
        style: typography.body.copyWith(color: colors.textPrimary),
        placeholderStyle: typography.body.copyWith(
          color: colors.textPlaceholder,
        ),
        cursorColor: colors.accent.fill,
      ),
    );

    // One semantics node: the label names the field.
    return MergeSemantics(
      child: Opacity(
        opacity: enabled ? 1 : colors.disabledOpacity,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              label,
              style: typography.caption.copyWith(color: colors.textSecondary),
            ),
            // Room for the focus ring, which is drawn outside the field.
            SizedBox(
              height:
                  tokens.metrics.focusRingGap +
                  tokens.metrics.focusRingWidth +
                  tokens.spacing.xxs,
            ),
            field,
          ],
        ),
      ),
    );
  }
}

/// A time of day, shown as `HH:mm`.
///
/// On a desktop it is a field to type in with a list of times below it, a
/// [step] apart, as calendar apps offer them: click one, or move through
/// them with the arrow keys and take one with Enter. Typing is forgiving:
/// "9", "930", "9:30" and "21.15" all work, and the time is taken when the
/// field is submitted or loses focus; anything else puts the previous time
/// back. With touch a tap asks with [showAppTimePicker] instead.
class AppTimeField extends StatefulWidget {
  const AppTimeField({
    super.key,
    required this.value,
    required this.onChanged,
    required this.semanticLabel,
    this.step = const Duration(minutes: 15),
    this.enabled = true,
  });

  /// Time since midnight, under 24 hours.
  final Duration value;
  final ValueChanged<Duration> onChanged;
  final String semanticLabel;
  final Duration step;
  final bool enabled;

  @override
  State<AppTimeField> createState() => _AppTimeFieldState();
}

/// Reads a time of day as [AppTimeField] accepts it; null if [text] is not
/// one.
Duration? parseTimeOfDay(String text) {
  final match = RegExp(
    r'^(\d{1,2})(?:[:.h]?(\d{2}))?$',
  ).firstMatch(text.trim().replaceAll(' ', ''));
  if (match == null) return null;
  final hours = int.parse(match.group(1)!);
  final minutes = int.parse(match.group(2) ?? '0');
  if (hours > 23 || minutes > 59) return null;
  return Duration(hours: hours, minutes: minutes);
}

String formatTimeOfDay(Duration time) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(time.inHours % 24)}:${two(time.inMinutes % 60)}';
}

class _AppTimeFieldState extends State<AppTimeField> {
  late final TextEditingController _controller = TextEditingController(
    text: formatTimeOfDay(widget.value),
  )..addListener(_onTyped);
  late final FocusNode _focusNode = FocusNode(onKeyEvent: _onKey)
    ..addListener(_onFocusChange);
  final OverlayPortalController _list = OverlayPortalController();
  final LayerLink _link = LayerLink();

  /// The time in the list the arrow keys have reached, or the one closest
  /// to what is typed.
  Duration? _highlighted;

  /// Whether the list opens above the field, for want of room below.
  bool _above = false;

  List<Duration> get _times => AppTimeList.timesFor(widget.step, widget.value);

  @override
  void didUpdateWidget(AppTimeField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && !_focusNode.hasFocus) {
      _controller.text = formatTimeOfDay(widget.value);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (_focusNode.hasFocus) {
      _controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _controller.text.length,
      );
      _open();
    } else {
      _close();
      _commit();
    }
  }

  void _onTyped() {
    if (!_focusNode.hasFocus) return;
    final typed = parseTimeOfDay(_controller.text);
    if (typed == null) return;
    final nearest = AppTimeList.nearest(_times, typed);
    if (nearest != _highlighted) setState(() => _highlighted = nearest);
  }

  void _open() {
    if (_list.isShowing || !widget.enabled) return;
    final tokens = context.tokens;
    final box = context.findRenderObject() as RenderBox?;
    final overlay = Overlay.maybeOf(context)?.context.findRenderObject();
    if (box != null && box.hasSize && overlay is RenderBox) {
      // Seven rows, the panel's padding and the gap to the field.
      final needed = 7 * tokens.metrics.menuItemHeight + 3 * tokens.spacing.xs;
      final top = box.localToGlobal(Offset.zero, ancestor: overlay).dy;
      final below = overlay.size.height - top - box.size.height;
      _above = below < needed && top > below;
    }
    setState(() {
      _highlighted = AppTimeList.nearest(
        _times,
        parseTimeOfDay(_controller.text) ?? widget.value,
      );
    });
    _list.show();
  }

  void _close() {
    if (_list.isShowing) _list.hide();
  }

  void _commit() {
    final parsed = parseTimeOfDay(_controller.text);
    _controller.text = formatTimeOfDay(parsed ?? widget.value);
    if (parsed != null && parsed != widget.value) widget.onChanged(parsed);
  }

  void _pick(Duration time) {
    _controller.text = formatTimeOfDay(time);
    _close();
    if (time != widget.value) widget.onChanged(time);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final open = _list.isShowing;
    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      if (!open) {
        _open();
        return KeyEventResult.handled;
      }
      final times = _times;
      final from = times.indexOf(
        AppTimeList.nearest(times, _highlighted ?? widget.value),
      );
      final next =
          times[(key == LogicalKeyboardKey.arrowDown ? from + 1 : from - 1)
              .clamp(0, times.length - 1)];
      setState(() => _highlighted = next);
      _controller
        ..text = formatTimeOfDay(next)
        ..selection = TextSelection(
          baseOffset: 0,
          extentOffset: _controller.text.length,
        );
      return KeyEventResult.handled;
    }
    if (!open) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      final highlighted = _highlighted;
      if (parseTimeOfDay(_controller.text) == null && highlighted != null) {
        _pick(highlighted);
      } else {
        _close();
        _commit();
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      _controller.text = formatTimeOfDay(widget.value);
      _close();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _ask() async {
    final picked = await showAppTimePicker(context, initial: widget.value);
    if (picked != null && picked != widget.value && mounted) {
      widget.onChanged(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final style = tokens.typography.body.copyWith(
      color: colors.textPrimary,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final radius = BorderRadius.circular(tokens.radii.md);
    final padding = tokens.spacing.sm;
    final textWidth = (TextPainter(
      text: TextSpan(text: '00:00', style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout()).width;
    final decoration = BoxDecoration(
      color: colors.fillField,
      borderRadius: radius,
    );

    final Widget field;
    if (tokens.isTouchPlatform) {
      field = AppPressable(
        onPressed: widget.enabled ? _ask : null,
        semanticLabel:
            '${widget.semanticLabel}, ${formatTimeOfDay(widget.value)}',
        focusRingRadius: radius,
        builder: (context, state) => DecoratedBox(
          decoration: decoration,
          child: Center(
            child: Text(formatTimeOfDay(widget.value), style: style),
          ),
        ),
      );
    } else {
      final rtl = Directionality.of(context) == TextDirection.rtl;
      final end = rtl ? -1.0 : 1.0;
      final gap = tokens.spacing.xs;
      field = Semantics(
        label: widget.semanticLabel,
        child: CompositedTransformTarget(
          link: _link,
          child: OverlayPortal(
            controller: _list,
            overlayChildBuilder: (context) => Align(
              alignment: AlignmentDirectional.topStart,
              child: CompositedTransformFollower(
                link: _link,
                showWhenUnlinked: false,
                // Under the field's end, where it sits in a row.
                targetAnchor: Alignment(end, _above ? -1 : 1),
                followerAnchor: Alignment(end, _above ? 1 : -1),
                offset: Offset(0, _above ? -gap : gap),
                // Clicks in the list count as clicks in the field, which
                // keeps its focus.
                child: TextFieldTapRegion(
                  child: AppSurface(
                    level: AppSurfaceLevel.overlay,
                    borderRadius: BorderRadius.circular(tokens.radii.md),
                    padding: EdgeInsets.all(tokens.spacing.xs),
                    child: AppTimeList(
                      selected: widget.value,
                      highlighted: _highlighted,
                      step: widget.step,
                      onSelected: _pick,
                    ),
                  ),
                ),
              ),
            ),
            child: _FieldFocusRing(
              focusNode: _focusNode,
              borderRadius: radius,
              builder: (context, node) => CupertinoTextField(
                controller: _controller,
                focusNode: node,
                enabled: widget.enabled,
                maxLines: 1,
                textAlign: TextAlign.center,
                textAlignVertical: TextAlignVertical.center,
                keyboardType: TextInputType.datetime,
                autocorrect: false,
                enableSuggestions: false,
                onTap: _open,
                onSubmitted: (_) => _commit(),
                padding: EdgeInsets.symmetric(horizontal: padding),
                decoration: decoration,
                style: style,
                cursorColor: colors.accent.fill,
              ),
            ),
          ),
        ),
      );
    }

    return Opacity(
      opacity: widget.enabled ? 1 : colors.disabledOpacity,
      child: SizedBox(
        // Room for the caret after the last digit.
        width: textWidth + 2 * padding + tokens.spacing.xxs,
        height: tokens.isTouchPlatform
            ? tokens.metrics.minTouchTarget
            : tokens.metrics.controlHeight,
        child: field,
      ),
    );
  }
}

/// Draws the focus ring around a text field for as long as it has focus,
/// owning a [FocusNode] when the caller does not pass one.
class _FieldFocusRing extends StatefulWidget {
  const _FieldFocusRing({
    required this.focusNode,
    required this.borderRadius,
    required this.builder,
  });

  final FocusNode? focusNode;
  final BorderRadius borderRadius;
  final Widget Function(BuildContext context, FocusNode node) builder;

  @override
  State<_FieldFocusRing> createState() => _FieldFocusRingState();
}

class _FieldFocusRingState extends State<_FieldFocusRing> {
  FocusNode? _ownFocusNode;
  FocusNode get _focusNode =>
      widget.focusNode ?? (_ownFocusNode ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(_FieldFocusRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _ownFocusNode)?.removeListener(_onFocusChange);
      _focusNode.addListener(_onFocusChange);
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _ownFocusNode?.dispose();
    super.dispose();
  }

  void _onFocusChange() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final forcedFocus = AppInteractionOverride.maybeOf(context)?.focused;
    return AppFocusRing(
      visible: _focusNode.hasFocus || (forcedFocus ?? false),
      borderRadius: widget.borderRadius,
      child: widget.builder(context, _focusNode),
    );
  }
}
