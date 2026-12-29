import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/window_chrome.dart';

/// A page of its own, such as the settings: a bar with a way back, a large
/// title that scrolls away (its small copy then shows in the bar), and the
/// [children] centred on the grouped background. Opened with
/// [pushAppPage], or shown in place, e.g. as a phone's details page.
///
/// Escape and the bar's back button call [onBack], which defaults to
/// leaving the page's route.
class ShellPage extends StatefulWidget {
  const ShellPage({
    super.key,
    required this.title,
    required this.children,
    this.intro,
    this.onBack,
    this.backLabel,
    this.actions = const [],
    this.background,
  });

  final String title;
  final List<Widget> children;

  /// A sentence under the large title on what the page is for.
  final String? intro;
  final VoidCallback? onBack;

  /// Where back leads, shown beside the chevron, e.g. "Settings".
  final String? backLabel;

  /// Buttons at the end of the bar.
  final List<Widget> actions;

  /// Defaults to [AppColors.groupedBackground].
  final Color? background;

  @override
  State<ShellPage> createState() => _ShellPageState();
}

class _ShellPageState extends State<ShellPage> {
  final ScrollController _scroll = ScrollController();
  final GlobalKey _largeTitle = GlobalKey(debugLabel: 'large title');
  bool _titleInBar = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    final box = _largeTitle.currentContext?.findRenderObject() as RenderBox?;
    final height = box?.hasSize == true ? box!.size.height : 0.0;
    final inBar = _scroll.offset > height * 0.6;
    if (inBar != _titleInBar) setState(() => _titleInBar = inBar);
  }

  void _back() {
    final onBack = widget.onBack;
    if (onBack != null) {
      onBack();
    } else {
      unawaited(Navigator.of(context).maybePop());
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final metrics = tokens.metrics;
    final typography = tokens.typography;
    final l10n = AppLocalizations.of(context);
    final media = MediaQuery.of(context);
    final backLabel = widget.backLabel;
    final gutter = tokens.isTouchPlatform ? spacing.md : spacing.xl;

    final back = AppPressable(
      onPressed: _back,
      semanticLabel: backLabel == null ? l10n.back : '${l10n.back}, $backLabel',
      focusRingRadius: BorderRadius.circular(tokens.radii.sm),
      builder: (context, state) => Opacity(
        opacity: state.pressed ? 0.5 : 1,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              AppIcons.back,
              size: metrics.iconSize + spacing.xxs,
              color: colors.accentText,
            ),
            if (backLabel != null)
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: metrics.sidebarWidth / 2),
                child: Text(
                  backLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: typography.body.copyWith(color: colors.accentText),
                ),
              ),
          ],
        ),
      ),
    );

    final bar = SizedBox(
      height: metrics.toolbarHeight,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(child: WindowDragArea()),
          // Under the bar once content scrolls beneath it, as on iOS.
          PositionedDirectional(
            start: 0,
            end: 0,
            bottom: 0,
            child: AnimatedOpacity(
              opacity: _titleInBar ? 1 : 0,
              duration: tokens.motion.quick,
              curve: tokens.motion.standardCurve,
              child: const AppDivider(),
            ),
          ),
          Padding(
            padding: EdgeInsetsDirectional.only(
              start: spacing.sm,
              end: spacing.sm + captionInset(context).width,
            ),
            child: NavigationToolbar(
              leading: back,
              middle: AnimatedOpacity(
                opacity: _titleInBar ? 1 : 0,
                duration: tokens.motion.quick,
                curve: tokens.motion.standardCurve,
                child: Text(
                  widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: typography.headline.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: widget.actions,
              ),
            ),
          ),
        ],
      ),
    );

    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _back},
      child: FocusScope(
        autofocus: true,
        child: ColoredBox(
          color: widget.background ?? colors.groupedBackground,
          child: Column(
            children: [
              SizedBox(height: media.padding.top),
              bar,
              Expanded(
                // The keyboard shortens the page rather than covering its
                // end, so the field being typed in scrolls into view.
                child: Padding(
                  padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
                  child: AppScrollView(
                    controller: _scroll,
                    padding: EdgeInsets.only(
                      bottom:
                          (media.viewInsets.bottom == 0
                              ? media.padding.bottom
                              : 0) +
                          spacing.xl,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: metrics.pageMaxWidth + 2 * gutter,
                        ),
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: gutter),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                key: _largeTitle,
                                padding: EdgeInsetsDirectional.only(
                                  start: spacing.xs,
                                  bottom: spacing.lg,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Semantics(
                                      header: true,
                                      child: Text(
                                        widget.title,
                                        style: typography.largeTitle.copyWith(
                                          color: colors.textPrimary,
                                        ),
                                      ),
                                    ),
                                    if (widget.intro case final intro?) ...[
                                      SizedBox(height: spacing.xs),
                                      Text(
                                        intro,
                                        style: typography.body.copyWith(
                                          color: colors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              for (final (index, child)
                                  in widget.children.indexed) ...[
                                if (index > 0) SizedBox(height: spacing.xl),
                                child,
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
