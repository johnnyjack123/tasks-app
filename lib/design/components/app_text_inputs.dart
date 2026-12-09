import 'package:flutter/cupertino.dart';

import '../theme/app_theme.dart';
import 'app_pressable.dart';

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
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String? placeholder;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final TapRegionCallback? onTapOutside;
  final bool autofocus;
  final AppInlineTextVariant variant;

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

    return CupertinoTextField.borderless(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      placeholder: placeholder,
      padding: EdgeInsets.zero,
      maxLines: wrap ? null : 1,
      style: base.copyWith(color: color ?? colors.textPrimary),
      placeholderStyle: base.copyWith(color: colors.textPlaceholder),
      cursorColor: colors.accent.fill,
      textInputAction: TextInputAction.done,
      onSubmitted: onSubmitted,
      onChanged: onChanged,
      onTapOutside: onTapOutside,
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

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final radius = BorderRadius.circular(tokens.radii.md);

    return _FieldFocusRing(
      focusNode: focusNode,
      borderRadius: radius,
      builder: (context, node) => CupertinoTextField(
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
        padding: EdgeInsets.all(tokens.spacing.sm),
        decoration: BoxDecoration(
          color: colors.fillField,
          borderRadius: radius,
        ),
        style: tokens.typography.body.copyWith(color: colors.textPrimary),
        placeholderStyle: tokens.typography.body.copyWith(
          color: colors.textPlaceholder,
        ),
        cursorColor: colors.accent.fill,
      ),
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
