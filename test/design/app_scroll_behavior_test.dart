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
}
