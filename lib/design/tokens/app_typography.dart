import 'package:flutter/widgets.dart';

/// Type scale of the app.
///
/// Styles carry size, weight, line height and tracking only; components add
/// the colour from [AppColors], so the same scale works in every palette.
@immutable
class AppTypography {
  const AppTypography({
    required this.largeTitle,
    required this.title,
    required this.headline,
    required this.body,
    required this.bodyEmphasis,
    required this.callout,
    required this.caption,
    required this.captionEmphasis,
    required this.metric,
  });

  /// List header, e.g. the coloured "Heute" above the tasks.
  final TextStyle largeTitle;
  final TextStyle title;

  /// Section headers inside grouped views.
  final TextStyle headline;

  /// Task titles and most running text.
  final TextStyle body;
  final TextStyle bodyEmphasis;

  /// Task notes.
  final TextStyle callout;

  /// Dates, counts and other metadata.
  final TextStyle caption;

  /// Sidebar section labels.
  final TextStyle captionEmphasis;

  /// Large numbers on smart-list tiles; uses tabular figures so counts do not
  /// shift horizontally when they change.
  final TextStyle metric;

  /// Builds the scale for [platform].
  ///
  /// Apple platforms get the system San Francisco font. It may not be shipped
  /// to other platforms (Apple font licence), so those use the bundled Inter,
  /// which has very similar proportions.
  factory AppTypography.forPlatform(TargetPlatform platform) {
    final isApple =
        platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
    final textFamily = isApple ? 'CupertinoSystemText' : 'Inter';
    final displayFamily = isApple ? 'CupertinoSystemDisplay' : 'Inter';

    TextStyle style(
      String family,
      double size,
      FontWeight weight,
      double height,
      double tracking, {
      List<FontFeature> features = const [],
    }) {
      return TextStyle(
        fontFamily: family,
        fontFamilyFallback: _fallback,
        fontSize: size,
        fontWeight: weight,
        height: height,
        letterSpacing: tracking,
        leadingDistribution: TextLeadingDistribution.even,
        fontFeatures: features,
      );
    }

    // Phones are read at arm's length: iOS's text sizes (17 pt body, 34 pt
    // large title), and heavier weights, which hold up better on a small,
    // dense screen than the thin desktop cuts.
    final touch =
        platform == TargetPlatform.iOS ||
        platform == TargetPlatform.android ||
        platform == TargetPlatform.fuchsia;
    if (touch) {
      return AppTypography(
        largeTitle: style(displayFamily, 34, FontWeight.w700, 1.12, -0.9),
        title: style(displayFamily, 22, FontWeight.w700, 1.2, -0.4),
        headline: style(textFamily, 17, FontWeight.w600, 1.3, -0.3),
        body: style(textFamily, 17, FontWeight.w500, 1.3, -0.25),
        bodyEmphasis: style(textFamily, 17, FontWeight.w700, 1.3, -0.25),
        callout: style(textFamily, 15, FontWeight.w400, 1.33, -0.15),
        caption: style(textFamily, 13.5, FontWeight.w500, 1.3, -0.05),
        captionEmphasis: style(textFamily, 15, FontWeight.w700, 1.3, -0.1),
        metric: style(
          displayFamily,
          32,
          FontWeight.w700,
          1.0,
          -0.7,
          features: const [FontFeature.tabularFigures()],
        ),
      );
    }

    // Inter tracks wider than SF at display sizes; the negative letter spacing
    // below brings large titles close to Apple's optical tracking.
    return AppTypography(
      largeTitle: style(displayFamily, 28, FontWeight.w700, 1.15, -0.6),
      title: style(displayFamily, 20, FontWeight.w600, 1.2, -0.3),
      headline: style(textFamily, 15, FontWeight.w600, 1.3, -0.2),
      body: style(textFamily, 14, FontWeight.w400, 1.35, -0.1),
      bodyEmphasis: style(textFamily, 14, FontWeight.w600, 1.35, -0.1),
      callout: style(textFamily, 13, FontWeight.w400, 1.35, -0.05),
      caption: style(textFamily, 12, FontWeight.w400, 1.3, 0),
      captionEmphasis: style(textFamily, 12, FontWeight.w600, 1.3, 0),
      metric: style(
        displayFamily,
        26,
        FontWeight.w700,
        1.0,
        -0.5,
        features: const [FontFeature.tabularFigures()],
      ),
    );
  }

  static const List<String> _fallback = [
    'Segoe UI Variable Text',
    'Segoe UI',
    'Roboto',
    'Noto Sans',
  ];
}
