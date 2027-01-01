import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/widgets/hide_on_scroll.dart';

/// The bars leave while the page moves down and are back the moment it rests.
/// It used to be a clock: 120 ms without movement counted as rest, so the
/// bars flickered in and out under a finger that moved slowly.
void main() {
  late ValueNotifier<bool> hidden;
  late List<bool> changes;

  setUp(() {
    hidden = ValueNotifier(false);
    changes = [];
    hidden.addListener(() => changes.add(hidden.value));
  });

  Future<void> pump(WidgetTester tester, {bool stay = false}) =>
      tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: HideOnScroll(
            hidden: hidden,
            stay: stay,
            child: ListView.builder(
              itemExtent: 60,
              itemBuilder: (_, i) => Text('row $i'),
            ),
          ),
        ),
      ));

  testWidgets('a slow finger that stops and goes on never brings them back',
      (tester) async {
    await pump(tester);
    final finger = await tester.startGesture(const Offset(400, 500));
    for (var i = 0; i < 6; i++) {
      await finger.moveBy(const Offset(0, -30));
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(hidden.value, isTrue);
    expect(changes, [true]);
    await finger.up();
    await tester.pumpAndSettle();
    expect(hidden.value, isFalse, reason: 'the page rests');
    expect(changes, [true, false]);
  });

  testWidgets('they stay away while a fling still runs', (tester) async {
    await pump(tester);
    await tester.fling(find.byType(ListView), const Offset(0, -400), 2000);
    await tester.pump(const Duration(milliseconds: 200));
    expect(hidden.value, isTrue);
    await tester.pumpAndSettle();
    expect(hidden.value, isFalse);
  });

  testWidgets('moving up shows them at once', (tester) async {
    await pump(tester);
    final finger = await tester.startGesture(const Offset(400, 500));
    await finger.moveBy(const Offset(0, -200));
    await tester.pump();
    await finger.moveBy(const Offset(0, -200));
    await tester.pump();
    expect(hidden.value, isTrue);
    await finger.moveBy(const Offset(0, 40));
    await tester.pump();
    expect(hidden.value, isFalse);
    await finger.up();
    await tester.pumpAndSettle();
  });

  testWidgets('a mouse wheel leaves them where they are', (tester) async {
    await pump(tester);
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(mouse.hover(const Offset(400, 300)));
    for (var i = 0; i < 4; i++) {
      await tester.sendEventToBinding(mouse.scroll(const Offset(0, 120)));
      await tester.pump(const Duration(milliseconds: 16));
      expect(hidden.value, isFalse);
    }
    await tester.pumpAndSettle();
  });

  testWidgets('while entries are picked they never leave', (tester) async {
    await pump(tester, stay: true);
    final finger = await tester.startGesture(const Offset(400, 500));
    await finger.moveBy(const Offset(0, -200));
    await tester.pump();
    expect(hidden.value, isFalse);
    await finger.up();
    await tester.pumpAndSettle();
  });
}
