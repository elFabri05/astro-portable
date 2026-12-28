import 'package:astro_portable/widgets/zoomable.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const content = Key('content');
  late ScrollController scroll;

  // A 400x400 zoomable at the top of a scrolling page, like the home screen.
  Future<void> pump(WidgetTester tester) {
    scroll = ScrollController();
    return tester.pumpWidget(MaterialApp(
      home: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 400,
          child: ListView(controller: scroll, children: const [
            SizedBox(
              height: 400,
              child: Zoomable(child: SizedBox.expand(key: content)),
            ),
            SizedBox(height: 2000),
          ]),
        ),
      ),
    ));
  }

  Rect rect(WidgetTester t) {
    final box = t.renderObject<RenderBox>(find.byKey(content));
    return Rect.fromPoints(box.localToGlobal(Offset.zero),
        box.localToGlobal(box.size.bottomRight(Offset.zero)));
  }

  Future<void> pinch(WidgetTester t, Offset direction,
      {double from = 40, double to = 80}) async {
    const c = Offset(200, 200);
    final a = await t.startGesture(c - direction * from, pointer: 11);
    final b = await t.startGesture(c + direction * from, pointer: 12);
    for (var i = 1; i <= 10; i++) {
      final r = from + (to - from) * i / 10;
      await a.moveTo(c - direction * r);
      await b.moveTo(c + direction * r);
      await t.pump();
    }
    await a.up();
    await b.up();
    await t.pumpAndSettle();
  }

  for (final (name, dir) in [
    ('horizontal', const Offset(1, 0)),
    ('vertical', const Offset(0, 1)),
  ]) {
    testWidgets('$name pinch zooms about the fingers, page stays put',
        (t) async {
      await pump(t);
      await pinch(t, dir);
      expect(rect(t).width, closeTo(800, 1));
      // The simulated fingers move one after the other, so the gesture starts
      // with its midpoint 2 px off centre; at 2x that is a 4 px shift.
      expect((rect(t).center - const Offset(200, 200)).distance,
          lessThanOrEqualTo(4.5));
      expect(scroll.offset, 0);
    });
  }

  testWidgets('one finger scrolls the page at normal size', (t) async {
    await pump(t);
    await t.dragFrom(const Offset(200, 300), const Offset(0, -150));
    await t.pumpAndSettle();
    expect(scroll.offset, greaterThan(50));
  });

  testWidgets('one finger pans while zoomed, stopping at the edge', (t) async {
    await pump(t);
    await pinch(t, const Offset(1, 0));
    await t.timedDragFrom(const Offset(200, 200), const Offset(0, -100),
        const Duration(milliseconds: 300));
    await t.pumpAndSettle();
    expect(scroll.offset, 0);
    expect(rect(t).top, lessThan(-250));
    await t.timedDragFrom(const Offset(200, 390), const Offset(0, -380),
        const Duration(milliseconds: 300));
    await t.pumpAndSettle();
    expect(rect(t).bottom, closeTo(400, 1));
  });

  testWidgets('pinching in stops at normal size; double-tap resets', (t) async {
    await pump(t);
    await pinch(t, const Offset(1, 0), from: 80, to: 30);
    expect(rect(t).width, closeTo(400, 1));

    await pinch(t, const Offset(1, 0));
    await t.tapAt(const Offset(200, 200));
    await t.pump(kDoubleTapMinTime);
    await t.tapAt(const Offset(200, 200));
    await t.pumpAndSettle();
    expect(rect(t), const Rect.fromLTWH(0, 0, 400, 400));
  });
}
