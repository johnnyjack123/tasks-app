import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';

/// A web address found in text: where it is and where it leads.
typedef AppLink = ({int start, int end, Uri url});

final _candidate = RegExp(
  r'''(?:https?://|www\.)[^\s<>"]+''',
  caseSensitive: false,
);

/// Punctuation that ends a sentence rather than an address.
const _trailing = '.,;:!?\'"»«“”‘’';

/// The web addresses in [text]: anything starting with `http://`,
/// `https://` or `www.`, without punctuation that follows it in a sentence.
List<AppLink> findLinks(String text) {
  final links = <AppLink>[];
  for (final match in _candidate.allMatches(text)) {
    var end = match.end;
    while (end > match.start) {
      final last = text[end - 1];
      final candidate = text.substring(match.start, end);
      // A closing bracket belongs to the address only if it opens one too,
      // as in Wikipedia's "Foo_(bar)".
      final unbalanced =
          (last == ')' &&
              '('.allMatches(candidate).length <
                  ')'.allMatches(candidate).length) ||
          (last == ']' &&
              '['.allMatches(candidate).length <
                  ']'.allMatches(candidate).length);
      if (!_trailing.contains(last) && !unbalanced) break;
      end--;
    }
    final address = text.substring(match.start, end);
    final url = Uri.tryParse(
      address.toLowerCase().startsWith('www.') ? 'https://$address' : address,
    );
    if (url != null && url.host.contains('.')) {
      links.add((start: match.start, end: end, url: url));
    }
  }
  return links;
}

/// Opens the links of the [AppLinkText]s and [AppLinkTextController]s
/// below it, e.g. in the browser.
class AppLinkOpener extends InheritedWidget {
  const AppLinkOpener({super.key, required this.open, required super.child});

  final ValueChanged<Uri> open;

  /// Null where nothing opens links; they then show as plain text.
  static ValueChanged<Uri>? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppLinkOpener>()?.open;

  @override
  bool updateShouldNotify(AppLinkOpener oldWidget) => open != oldWidget.open;
}

/// The style of a link inside text in [style]: the accent colour of text,
/// underlined.
TextStyle appLinkStyle(AppThemeData tokens, TextStyle style) => style.copyWith(
  color: tokens.colors.accentText,
  decoration: TextDecoration.underline,
  decorationColor: tokens.colors.accentText,
);

/// [text] as spans, its links in [linkStyle], opening through [open] when
/// tapped. The recognizers it makes are added to [recognizers]; whoever
/// owns that list disposes them.
TextSpan linkSpan(
  String text, {
  required TextStyle style,
  required TextStyle linkStyle,
  required List<GestureRecognizer> recognizers,
  ValueChanged<Uri>? open,
  List<AppLink>? links,
}) {
  links ??= findLinks(text);
  if (links.isEmpty) return TextSpan(text: text, style: style);
  final children = <InlineSpan>[];
  var at = 0;
  for (final link in links) {
    if (link.start > at) {
      children.add(TextSpan(text: text.substring(at, link.start)));
    }
    TapGestureRecognizer? recognizer;
    if (open != null) {
      recognizer = TapGestureRecognizer()..onTap = () => open(link.url);
      recognizers.add(recognizer);
    }
    children.add(
      TextSpan(
        text: text.substring(link.start, link.end),
        style: linkStyle,
        recognizer: recognizer,
        mouseCursor: recognizer == null ? null : SystemMouseCursors.click,
      ),
    );
    at = link.end;
  }
  if (at < text.length) children.add(TextSpan(text: text.substring(at)));
  return TextSpan(style: style, children: children);
}

/// Text whose web addresses show as links and open when tapped, through
/// the nearest [AppLinkOpener].
class AppLinkText extends StatefulWidget {
  const AppLinkText(
    this.text, {
    super.key,
    required this.style,
    this.maxLines,
    this.overflow = TextOverflow.clip,
  });

  final String text;
  final TextStyle style;
  final int? maxLines;
  final TextOverflow overflow;

  @override
  State<AppLinkText> createState() => _AppLinkTextState();
}

class _AppLinkTextState extends State<AppLinkText> {
  final List<GestureRecognizer> _recognizers = [];

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final span = linkSpan(
      widget.text,
      style: widget.style,
      linkStyle: appLinkStyle(context.tokens, widget.style),
      recognizers: _recognizers,
      open: AppLinkOpener.maybeOf(context),
    );
    return Text.rich(
      span,
      maxLines: widget.maxLines,
      overflow: widget.overflow,
    );
  }
}

/// A text controller that shows the web addresses in what is typed as
/// links. They do not open from a field being edited, where a tap places
/// the cursor; see [AppTextArea.links] for a field that opens them while
/// it is not being edited.
class AppLinkTextController extends TextEditingController {
  AppLinkTextController({super.text});

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final links = findLinks(text);
    // Composing text (an input method's underline) wins; links come back
    // once it is committed.
    if (links.isEmpty || (withComposing && value.isComposingRangeValid)) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final base = style ?? const TextStyle();
    return linkSpan(
      text,
      style: base,
      linkStyle: appLinkStyle(context.tokens, base),
      recognizers: const [],
      links: links,
    );
  }
}

/// Shows [field]'s text with links that open on a tap while [node] does
/// not have focus. Flutter's text fields take every tap themselves, so the
/// same text lies over the field, at [padding] inside it, in [style]; the
/// field's own text is hidden by [field] getting a transparent colour. A
/// tap beside a link focuses the field.
class AppLinkOverlay extends StatelessWidget {
  const AppLinkOverlay({
    super.key,
    required this.controller,
    required this.node,
    required this.style,
    required this.padding,
    required this.field,
    this.maxLines,
  });

  final TextEditingController controller;
  final FocusNode node;
  final TextStyle style;
  final EdgeInsetsGeometry padding;
  final int? maxLines;

  /// Builds the field; `hideText` asks for a transparent text colour.
  final Widget Function(bool hideText) field;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller, node]),
      builder: (context, _) {
        final covered =
            !node.hasFocus &&
            AppLinkOpener.maybeOf(context) != null &&
            findLinks(controller.text).isNotEmpty;
        if (!covered) return field(false);
        return Stack(
          children: [
            field(true),
            Positioned.fill(
              child: MouseRegion(
                cursor: SystemMouseCursors.text,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: node.requestFocus,
                  child: Padding(
                    padding: padding,
                    child: Align(
                      alignment: AlignmentDirectional.topStart,
                      child: AppLinkText(
                        controller.text,
                        style: style,
                        maxLines: maxLines,
                        overflow: maxLines == null
                            ? TextOverflow.clip
                            : TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
