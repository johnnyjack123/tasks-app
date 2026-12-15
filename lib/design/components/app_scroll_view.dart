import 'package:flutter/widgets.dart';

/// A page that scrolls as one piece, as a [SingleChildScrollView] would,
/// for a scroll view that fills its space.
///
/// A [SingleChildScrollView] puts its offset back in range whenever it lays
/// out (`RenderSingleChildViewport.performLayout`), so a page held past its
/// end jumped back to it each time anything inside changed size. On a
/// desktop that happens while two fingers pull a page past its end: the rows
/// slide under the resting pointer, and the hover highlight of the row
/// coming under it lays the page out again. A sliver viewport, as the task
/// lists use, keeps the page where the fingers hold it.
///
/// Unlike a [SingleChildScrollView] it does not shrink to its [child]; for a
/// scroll view that should, keep that.
class AppScrollView extends StatelessWidget {
  const AppScrollView({
    super.key,
    this.controller,
    this.padding,
    required this.child,
  });

  final ScrollController? controller;
  final EdgeInsetsGeometry? padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final padding = this.padding;
    final Widget content = SliverToBoxAdapter(child: child);
    return CustomScrollView(
      controller: controller,
      slivers: [
        if (padding == null)
          content
        else
          SliverPadding(padding: padding, sliver: content),
      ],
    );
  }
}
