import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import 'app_link_text.dart';
import 'app_text_end_fade.dart';

/// Text that is struck through with a line drawn from start to end, line by
/// line, when [struck] turns true, and erased again when it turns false.
///
/// A [TextDecoration.lineThrough] cannot be animated, so the line is painted
/// over the text from its line metrics.
class AppStrikethroughText extends StatefulWidget {
  const AppStrikethroughText(
    this.text, {
    super.key,
    required this.struck,
    required this.style,
    required this.struckColor,
    this.links = false,
    this.maxLines,
  });

  final String text;
  final bool struck;

  /// Cuts the text after this many lines, the end of the last one fading
  /// out; null shows all of it.
  final int? maxLines;

  /// Shows web addresses in [text] as links that open on a tap, see
  /// [AppLinkText].
  final bool links;

  /// Style while not struck; its colour fades to [struckColor] as the line
  /// is drawn.
  final TextStyle style;
  final Color struckColor;

  @override
  State<AppStrikethroughText> createState() => _AppStrikethroughTextState();
}

class _AppStrikethroughTextState extends State<AppStrikethroughText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    value: widget.struck ? 1 : 0,
  );
  final List<GestureRecognizer> _recognizers = [];

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  void didUpdateWidget(AppStrikethroughText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.struck == oldWidget.struck) return;
    final motion = context.tokens.motion;
    // Quick, so the line reads as a reaction to the click, with a soft end.
    _controller
      ..duration = motion.standard
      ..reverseDuration = motion.exit;
    if (widget.struck) {
      unawaited(_controller.forward());
    } else {
      unawaited(_controller.reverse());
    }
  }

  @override
  void dispose() {
    _disposeRecognizers();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = tokens.motion.emphasizedCurve.transform(_controller.value);
        final color = Color.lerp(widget.style.color, widget.struckColor, t)!;
        final style = widget.style.copyWith(color: color);
        final maxLines = widget.maxLines;
        final overflow = maxLines == null ? null : TextOverflow.clip;
        _disposeRecognizers();
        final link = appLinkStyle(tokens, style);
        final text = widget.links
            ? Text.rich(
                linkSpan(
                  widget.text,
                  style: style,
                  linkStyle: link.copyWith(
                    color: Color.lerp(link.color, widget.struckColor, t),
                  ),
                  recognizers: _recognizers,
                  open: AppLinkOpener.maybeOf(context),
                ),
                maxLines: maxLines,
                overflow: overflow,
              )
            : Text(
                widget.text,
                style: style,
                maxLines: maxLines,
                overflow: overflow,
              );
        final struck = t == 0
            ? text
            : CustomPaint(
                foregroundPainter: _StrikePainter(
                  text: widget.text,
                  style: style,
                  maxLines: maxLines,
                  textDirection: Directionality.of(context),
                  textScaler: MediaQuery.textScalerOf(context),
                  progress: t,
                  color: color,
                  thickness: tokens.metrics.strikethroughThickness,
                ),
                child: text,
              );
        if (maxLines == null) return struck;
        return AppTextEndFade(
          text: widget.text,
          style: style,
          maxLines: maxLines,
          child: struck,
        );
      },
    );
  }
}

class _StrikePainter extends CustomPainter {
  _StrikePainter({
    required this.text,
    required this.style,
    required this.maxLines,
    required this.textDirection,
    required this.textScaler,
    required this.progress,
    required this.color,
    required this.thickness,
  });

  final String text;
  final TextStyle style;
  final int? maxLines;
  final TextDirection textDirection;
  final TextScaler textScaler;
  final double progress;
  final Color color;
  final double thickness;

  @override
  void paint(Canvas canvas, Size size) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: textDirection,
      textScaler: textScaler,
      maxLines: maxLines,
    )..layout(maxWidth: size.width);
    final lines = painter.computeLineMetrics();
    painter.dispose();

    final total = lines.fold<double>(0, (sum, line) => sum + line.width);
    var remaining = total * progress;
    final fontSize = textScaler.scale(style.fontSize ?? 14);
    final paint = Paint()
      ..color = color
      ..strokeWidth = thickness
      ..strokeCap = StrokeCap.round;
    for (final line in lines) {
      if (remaining <= 0) break;
      final length = remaining < line.width ? remaining : line.width;
      remaining -= length;
      // Roughly the middle of the lower-case letters, where typographic
      // strike-throughs sit.
      final y = line.baseline - fontSize * 0.3;
      final rtl = textDirection == TextDirection.rtl;
      final start = rtl ? line.left + line.width : line.left;
      final end = rtl ? start - length : start + length;
      canvas.drawLine(Offset(start, y), Offset(end, y), paint);
    }
  }

  @override
  bool shouldRepaint(_StrikePainter old) =>
      old.progress != progress ||
      old.text != text ||
      old.style != style ||
      old.maxLines != maxLines ||
      old.color != color ||
      old.thickness != thickness ||
      old.textScaler != textScaler ||
      old.textDirection != textDirection;
}
