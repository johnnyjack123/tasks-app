import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Fades out the end of the last line of a text cut short at [maxLines], so
/// the line reads as going on, where an ellipsis would end it.
///
/// [child] shows the text with the same [maxLines] and `TextOverflow.clip`;
/// [text] and [style] are measured to find whether, and where, it was cut.
/// Only the end of the last line fades; the lines above stay whole.
class AppTextEndFade extends SingleChildRenderObjectWidget {
  const AppTextEndFade({
    super.key,
    required this.text,
    required this.style,
    required this.maxLines,
    required Widget super.child,
  });

  final String text;
  final TextStyle style;
  final int maxLines;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderTextEndFade(
    text,
    style,
    maxLines,
    Directionality.of(context),
    MediaQuery.textScalerOf(context),
  );

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderTextEndFade)
      ..text = text
      ..style = style
      ..maxLines = maxLines
      ..textDirection = Directionality.of(context)
      ..textScaler = MediaQuery.textScalerOf(context);
  }
}

class _RenderTextEndFade extends RenderProxyBox {
  _RenderTextEndFade(
    this._text,
    this._style,
    this._maxLines,
    this._textDirection,
    this._textScaler,
  );

  String _text;
  set text(String value) {
    if (value == _text) return;
    _text = value;
    markNeedsLayout();
  }

  TextStyle _style;
  set style(TextStyle value) {
    if (value == _style) return;
    _style = value;
    markNeedsLayout();
  }

  int _maxLines;
  set maxLines(int value) {
    if (value == _maxLines) return;
    _maxLines = value;
    markNeedsLayout();
  }

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (value == _textDirection) return;
    _textDirection = value;
    markNeedsLayout();
  }

  TextScaler _textScaler;
  set textScaler(TextScaler value) {
    if (value == _textScaler) return;
    _textScaler = value;
    markNeedsLayout();
  }

  /// The end of the last line, in local coordinates; null while the text
  /// fits.
  Rect? _fade;

  @override
  bool get alwaysNeedsCompositing => child != null && _fade != null;

  @override
  void performLayout() {
    super.performLayout();
    final painter = TextPainter(
      text: TextSpan(text: _text, style: _style),
      textDirection: _textDirection,
      textScaler: _textScaler,
      maxLines: _maxLines,
    )..layout(maxWidth: constraints.maxWidth);
    Rect? fade;
    if (painter.didExceedMaxLines) {
      final last = painter.computeLineMetrics().last;
      // About two words: enough to read as fading, little enough to keep
      // the line legible.
      final length = math.min(painter.preferredLineHeight * 3, last.width / 2);
      final rtl = _textDirection == TextDirection.rtl;
      final end = rtl ? last.left : last.left + last.width;
      fade = Rect.fromLTRB(
        rtl ? end : end - length,
        last.baseline - last.ascent,
        rtl ? end + length : end,
        last.baseline + last.descent,
      );
    }
    painter.dispose();
    if ((fade == null) != (_fade == null)) markNeedsCompositingBitsUpdate();
    _fade = fade;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final fade = _fade;
    if (child == null || fade == null) {
      layer = null;
      super.paint(context, offset);
      return;
    }
    // A shader mask is drawn over its mask rect only, so everything outside
    // the end of the last line keeps its full opacity. The colours are
    // mask alphas, not design colours: opaque keeps, clear removes.
    const keep = Color(0xFFFFFFFF);
    const clear = Color(0x00FFFFFF);
    final rtl = _textDirection == TextDirection.rtl;
    final mask = (layer as ShaderMaskLayer?) ?? ShaderMaskLayer();
    mask
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(fade.width, 0),
        rtl ? const [clear, keep] : const [keep, clear],
      )
      ..maskRect = fade.shift(offset)
      ..blendMode = BlendMode.dstIn;
    layer = mask;
    context.pushLayer(mask, super.paint, offset);
  }
}
