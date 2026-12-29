import 'package:cupertino_ui/cupertino_ui.dart';

import '../theme/app_theme.dart';
import '../tokens/app_icons.dart';
import 'app_icon_badge.dart';
import 'app_menu.dart';
import 'app_pressable.dart';
import 'app_structure.dart';

/// Rows on a rounded card, with an optional header above and footer below:
/// the grouped lists of settings and details pages, as on iOS.
///
/// Belongs on [AppColors.groupedBackground]; the card is
/// [AppColors.groupedCard], separated by the theme's raised elevation.
class AppFormSection extends StatelessWidget {
  const AppFormSection({
    super.key,
    this.header,
    this.footer,
    this.footerAlert = false,
    required this.children,
  });

  final String? header;

  /// An explanation below the card, e.g. what a switch does.
  final String? footer;

  /// Shows [footer] in the danger colour and announces it, for an error.
  final bool footerAlert;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final radius = BorderRadius.circular(tokens.radii.lg);
    final header = this.header;
    final footer = this.footer;
    final caption = tokens.typography.caption.copyWith(
      color: colors.textSecondary,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (header != null)
          Semantics(
            header: true,
            child: Padding(
              padding: EdgeInsetsDirectional.only(
                start: spacing.md,
                end: spacing.md,
                bottom: spacing.xs,
              ),
              child: Text(
                header,
                style: tokens.typography.captionEmphasis.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ),
          ),
        DecoratedBox(
          decoration: tokens.elevation.raised.decoration(
            color: colors.groupedCard,
            radius: radius,
            hairline: tokens.metrics.hairline,
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, child) in children.indexed) ...[
                  if (index > 0)
                    AppDivider(indent: AppFormRow.dividerIndent(tokens, child)),
                  child,
                ],
              ],
            ),
          ),
        ),
        if (footer != null)
          Padding(
            padding: EdgeInsetsDirectional.only(
              start: spacing.md,
              end: spacing.md,
              top: spacing.xs,
            ),
            child: Semantics(
              liveRegion: footerAlert,
              child: Text(
                footer,
                style: footerAlert
                    ? caption.copyWith(color: colors.textDanger)
                    : caption,
              ),
            ),
          ),
      ],
    );
  }
}

/// One row of an [AppFormSection]: an optional leading badge, a title with
/// an optional subtitle, and at the end a value, a control or a chevron.
/// With [onPressed] the whole row is a button.
class AppFormRow extends StatelessWidget {
  const AppFormRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.value,
    this.trailing,
    this.onPressed,
    this.chevron = false,
    this.destructive = false,
    this.accent = false,
    this.below,
    this.semanticLabel,
    this.enabled = true,
    this.alert = false,
  });

  final String title;
  final String? subtitle;

  /// Shows [subtitle] in the danger colour, for a problem that needs the
  /// user, such as a failed sync.
  final bool alert;

  /// False dims a row with [onPressed] and ignores taps, e.g. while busy.
  final bool enabled;

  /// Usually an [AppIconBadge] with [AppIconBadge.square].
  final Widget? leading;

  /// Secondary text at the end, e.g. the chosen option.
  final String? value;

  /// A control at the end, e.g. an [AppSwitch].
  final Widget? trailing;
  final VoidCallback? onPressed;

  /// Shows that the row leads to a page of its own.
  final bool chevron;

  /// Title in the danger colour, for deleting or signing out.
  final bool destructive;

  /// Title in the accent colour, for an action such as "Connect".
  final bool accent;

  /// Content under the title line, e.g. a segmented control.
  final Widget? below;

  /// Spoken instead of title and value.
  final String? semanticLabel;

  /// Where the separator above [row] starts: under the title, past a
  /// leading badge, as on iOS.
  static double dividerIndent(AppThemeData tokens, Widget row) {
    final spacing = tokens.spacing;
    final hasLeading = row is AppFormRow && row.leading != null;
    return hasLeading
        ? spacing.md + tokens.metrics.badgeSmall + spacing.sm
        : spacing.md;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final typography = tokens.typography;
    final metrics = tokens.metrics;
    final leading = this.leading;
    final subtitle = this.subtitle;
    final value = this.value;
    final trailing = this.trailing;
    final below = this.below;
    final minHeight = tokens.isTouchPlatform
        ? metrics.minTouchTarget
        : metrics.controlHeight + 2 * spacing.xs;
    final titleColor = destructive
        ? colors.textDanger
        : accent
        ? colors.accentText
        : colors.textPrimary;

    Widget line(double width) => ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Row(
        children: [
          if (leading != null) ...[leading, SizedBox(width: spacing.sm)],
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: spacing.xs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: typography.body.copyWith(color: titleColor),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle,
                      style: typography.caption.copyWith(
                        color: alert ? colors.textDanger : colors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (value != null) ...[
            SizedBox(width: spacing.sm),
            // At most half the row, so a long value cannot push the title
            // out, and right at the end however short it is.
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width / 2),
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: typography.body.copyWith(color: colors.textSecondary),
              ),
            ),
          ],
          if (trailing != null) ...[SizedBox(width: spacing.sm), trailing],
          if (chevron) ...[
            SizedBox(width: spacing.xs),
            Icon(
              AppIcons.chevronRight,
              size: metrics.disclosureSize,
              color: colors.textPlaceholder,
            ),
          ],
        ],
      ),
    );

    Widget content(AppInteraction? state) => AnimatedContainer(
      duration: tokens.motion.quick,
      curve: tokens.motion.standardCurve,
      color: state == null
          ? null
          : state.pressed
          ? colors.fillPressed
          : state.hovered
          ? colors.fillHover
          : null,
      padding: EdgeInsetsDirectional.only(
        start: spacing.md,
        end: spacing.md,
        bottom: below == null ? 0 : spacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          LayoutBuilder(
            builder: (context, constraints) => line(constraints.maxWidth),
          ),
          ?below,
        ],
      ),
    );

    final onPressed = this.onPressed;
    if (onPressed == null) {
      // No node of its own: a trailing switch is announced with its own
      // label, which a row node would merge with the title into a repeat.
      final semanticLabel = this.semanticLabel;
      return semanticLabel == null
          ? content(null)
          : Semantics(
              container: true,
              label: semanticLabel,
              child: content(null),
            );
    }
    return AppPressable(
      onPressed: enabled ? onPressed : null,
      semanticLabel: semanticLabel ?? [title, ?value].join(', '),
      enlargeHitTarget: false,
      // Inside the card's rounded clip; a ring outside it would be cut off.
      focusRingRadius: BorderRadius.circular(tokens.radii.lg),
      builder: (context, state) => Opacity(
        opacity: state.enabled ? 1 : colors.disabledOpacity,
        child: content(state),
      ),
    );
  }
}

/// A setting with a few options as a row of an [AppFormSection]: the
/// chosen option shown by name, the others in a menu.
class AppFormChoiceRow<T extends Object> extends StatelessWidget {
  const AppFormChoiceRow({
    super.key,
    required this.title,
    required this.value,
    required this.options,
    required this.onChanged,
    this.leading,
    this.enabled = true,
  });

  final String title;
  final T value;

  /// The options in menu order, each with its label.
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  /// Usually an [AppIconBadge] with [AppIconBadge.square].
  final Widget? leading;

  /// False dims the row and keeps the menu closed.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return AppFormRow(
      leading: leading,
      title: title,
      value: options[value],
      enabled: enabled,
      trailing: Icon(
        AppIcons.choose,
        size: tokens.metrics.disclosureSize,
        color: tokens.colors.textPlaceholder,
      ),
      onPressed: () => showAppMenuBelow(context, [
        for (final MapEntry(key: option, value: label) in options.entries)
          AppMenuItem(
            label: label,
            checked: option == value,
            onSelected: () => onChanged(option),
          ),
      ], alignEnd: true),
    );
  }
}

/// A labelled text field as one row of an [AppFormSection], for forms such
/// as an account's address and password.
class AppFormFieldRow extends StatelessWidget {
  const AppFormFieldRow({
    super.key,
    required this.label,
    required this.controller,
    this.placeholder,
    this.obscureText = false,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.enabled = true,
    this.autofocus = false,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController controller;
  final String? placeholder;
  final bool obscureText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final bool enabled;
  final bool autofocus;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final typography = tokens.typography;
    final minHeight = tokens.isTouchPlatform
        ? tokens.metrics.minTouchTarget
        : tokens.metrics.controlHeight + 2 * spacing.xs;

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: spacing.md),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(height: spacing.xs),
            Text(
              label,
              style: typography.caption.copyWith(color: colors.textSecondary),
            ),
            CupertinoTextField.borderless(
              controller: controller,
              placeholder: placeholder,
              obscureText: obscureText,
              keyboardType: keyboardType,
              textInputAction: textInputAction,
              autofillHints: autofillHints,
              enabled: enabled,
              autofocus: autofocus,
              onSubmitted: onSubmitted,
              padding: EdgeInsets.symmetric(vertical: spacing.xxs),
              style: typography.body.copyWith(color: colors.textPrimary),
              placeholderStyle: typography.body.copyWith(
                color: colors.textPlaceholder,
              ),
              cursorColor: colors.accent.fill,
            ),
            SizedBox(height: spacing.xs),
          ],
        ),
      ),
    );
  }
}
