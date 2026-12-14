import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';

void main() {
  final desktop = TargetPlatformVariant.only(TargetPlatform.windows);

  testWidgets('on a desktop, a page let go past its end springs straight '
      'back, and only a little of it shows', (tester) async {
    await pumpTestApp(tester);
    await tester.tap(find.bySemanticsLabel('Einstellungen'));
    await tester.pumpAndSettle();
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).last)
        .position;
    final center = tester.getCenter(find.byType(Scrollable).last);

    // Two fingers on a touchpad, pushed on past the end and let go fast.
    final pad = TestPointer(1, PointerDeviceKind.trackpad);
    await tester.sendEventToBinding(pad.panZoomStart(center));
    var pan = Offset.zero;
    for (var i = 0; i < 40; i++) {
      pan += const Offset(0, -40);
      await tester.sendEventToBinding(pad.panZoomUpdate(center, pan: pan));
      await tester.pump(const Duration(milliseconds: 8));
    }
    final past = position.pixels - position.maxScrollExtent;
    expect(past, greaterThan(0));
    expect(past, lessThan(position.viewportDimension * 0.3));

    await tester.sendEventToBinding(pad.panZoomEnd());
    var last = position.pixels;
    for (var frame = 0; frame < 60; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(position.pixels, lessThanOrEqualTo(last));
      last = position.pixels;
    }
    await tester.pumpAndSettle();
    expect(position.pixels, position.maxScrollExtent);
  }, variant: desktop);

  /// The settings' scroll position, on a page as short as in a laptop's
  /// window, and where two fingers on a touchpad touch it.
  Future<(ScrollPosition, Offset)> settings(WidgetTester tester) async {
    await pumpTestApp(tester, size: const Size(1280, 720));
    await tester.tap(find.bySemanticsLabel('Einstellungen'));
    await tester.pumpAndSettle();
    final scrollable = find.byType(Scrollable).last;
    final position = tester.state<ScrollableState>(scrollable).position;
    expect(position.maxScrollExtent, inInclusiveRange(50, 400));
    return (position, tester.getCenter(scrollable));
  }

  // Windows reports a touchpad every 14 ms or so; a swipe moves 30 to 60
  // pixels between reports.
  const report = Duration(milliseconds: 14);

  testWidgets('on a desktop, a touchpad step taken at the end is braked as '
      'a finger would be, not passed on whole', (tester) async {
    final (position, center) = await settings(tester);
    position.jumpTo(position.maxScrollExtent);
    await tester.pump();

    final pad = TestPointer(1, PointerDeviceKind.trackpad);
    await tester.sendEventToBinding(pad.panZoomStart(center));
    // Past the slop, so the next step moves the page.
    await tester.sendEventToBinding(
      pad.panZoomUpdate(center, pan: const Offset(0, -20), timeStamp: report),
    );
    await tester.pump(report);
    final before = position.pixels;
    await tester.sendEventToBinding(
      pad.panZoomUpdate(
        center,
        pan: const Offset(0, -80),
        timeStamp: report * 2,
      ),
    );
    await tester.pump(report);
    // About a fifth of it, as many small steps would.
    expect(position.pixels - before, inInclusiveRange(1, 13));
    await tester.sendEventToBinding(pad.panZoomEnd(timeStamp: report * 2));
    await tester.pumpAndSettle();
    expect(position.pixels, position.maxScrollExtent);
  }, variant: desktop);

  testWidgets('on a desktop, a fling that reaches the end lands there with '
      'a small bump, not a swing past it', (tester) async {
    final (position, center) = await settings(tester);

    // A quick flick from the top that lifts off well before the end. The
    // time stamps give the speed it leaves with.
    final pad = TestPointer(1, PointerDeviceKind.trackpad);
    await tester.sendEventToBinding(pad.panZoomStart(center));
    var pan = Offset.zero;
    var time = Duration.zero;
    for (var i = 0; i < 4; i++) {
      pan += const Offset(0, -25);
      time += report;
      await tester.sendEventToBinding(
        pad.panZoomUpdate(center, pan: pan, timeStamp: time),
      );
      await tester.pump(report);
    }
    expect(position.pixels, lessThan(position.maxScrollExtent));
    await tester.sendEventToBinding(pad.panZoomEnd(timeStamp: time));

    var furthest = 0.0;
    for (var frame = 0; frame < 90; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      final past = position.pixels - position.maxScrollExtent;
      if (past > furthest) furthest = past;
    }
    expect(furthest, inInclusiveRange(1, 12));
    await tester.pumpAndSettle();
    expect(position.pixels, position.maxScrollExtent);
  }, variant: desktop);

  testWidgets('on a desktop, swipe after swipe at the end neither jumps '
      'nor rocks further out', (tester) async {
    final (position, center) = await settings(tester);
    position.jumpTo(position.maxScrollExtent);
    await tester.pump();

    final pad = TestPointer(1, PointerDeviceKind.trackpad);
    final peaks = <double>[];
    var time = Duration.zero;
    var last = position.pixels;
    for (var swipe = 0; swipe < 5; swipe++) {
      await tester.sendEventToBinding(pad.panZoomStart(center));
      var pan = Offset.zero;
      for (var i = 0; i < 4; i++) {
        pan += const Offset(0, -45);
        time += report;
        await tester.sendEventToBinding(
          pad.panZoomUpdate(center, pan: pan, timeStamp: time),
        );
        await tester.pump(report);
        // No step jumps the page out.
        expect(position.pixels - last, lessThan(12));
        last = position.pixels;
      }
      await tester.sendEventToBinding(pad.panZoomEnd(timeStamp: time));
      var peak = 0.0;
      // The next swipe follows a tenth of a second later.
      for (var frame = 0; frame < 6; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        peak = math.max(peak, position.pixels - position.maxScrollExtent);
        last = position.pixels;
      }
      peaks.add(peak);
    }
    // The page swings out with each swipe, but no further each time.
    expect(peaks.last, lessThan(60));
    expect(peaks.last - peaks[2], lessThan(6));
    await tester.pumpAndSettle();
    expect(position.pixels, position.maxScrollExtent);
  }, variant: desktop);
}
