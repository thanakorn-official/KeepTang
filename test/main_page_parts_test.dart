import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/utils/app_theme.dart';
import 'package:keeptang/utils/readable.dart';
import 'package:keeptang/widgets/add_bar.dart';
import 'package:keeptang/widgets/balance_ring.dart';
import 'package:keeptang/widgets/entry_row.dart';
import 'package:keeptang/widgets/pick_chip.dart';

import 'real_fonts.dart';

/// The pieces the main page is made of: what they must do whatever the
/// amounts, the names and the size of the text are.
void main() {
  // (The test font is twice as wide as any real one.)
  setUpAll(loadFonts);

  Widget page(Widget child, {bool dark = false, double text = 1}) =>
      MaterialApp(
        theme: dark ? AppThemes.darkTheme() : AppThemes.lightTheme(),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(text)),
            child: Scaffold(body: child),
          ),
        ),
      );

  RingSlice slice(String id, double size,
          {bool hidden = false, Color color = Colors.blue}) =>
      RingSlice(
        id: id,
        name: id,
        size: size,
        figure: '$size',
        color: color,
        icon: Icons.wallet_rounded,
        hidden: hidden,
      );

  group('the ring', () {
    BalanceRing ring(List<RingSlice> slices) => BalanceRing(
          size: 200,
          slices: slices,
          center: const SizedBox(),
          draw: const AlwaysStoppedAnimation(1),
          spoken: '',
        );

    test('a touch finds the slice under it, from the top, clockwise', () {
      final r = ring([slice('a', 50), slice('b', 25), slice('c', 25)]);
      expect(r.sliceAt(const Offset(185, 100)), 'a', reason: 'the right');
      expect(r.sliceAt(const Offset(40, 160)), 'b', reason: 'bottom left');
      expect(r.sliceAt(const Offset(40, 40)), 'c', reason: 'top left');
    });

    test('the hole and the corners are not part of it', () {
      final r = ring([slice('a', 1)]);
      expect(r.sliceAt(const Offset(100, 100)), isNull);
      expect(r.sliceAt(const Offset(2, 2)), isNull);
    });

    test('a hidden slice and an empty ring cannot be picked', () {
      expect(
          ring([slice('a', 50), slice('b', 50, hidden: true)])
              .sliceAt(const Offset(15, 100)),
          isNull);
      expect(ring([slice('a', 0)]).sliceAt(const Offset(185, 100)), isNull);
    });

    test("a bank's dark colour is made light enough for a dark page", () {
      const page = Color(0xFF121314), purple = Color(0xFF4E2A84);
      expect(Readable.contrast(purple, page), lessThan(3));
      final seen = slice('SCB', 1, color: purple).seenOn(page, Brightness.dark);
      expect(Readable.contrast(seen.color, page), greaterThanOrEqualTo(3));
      // ... and kept where it is seen well already.
      expect(
          slice('SCB', 1, color: purple)
              .seenOn(Colors.white, Brightness.light)
              .color
              .toARGB32(),
          HSLColor.fromColor(purple).toColor().toARGB32());
    });
  });

  group('an entry', () {
    Widget row() => EntryRow(
          title: 'เสื้อเชิ้ตสองตัวลดราคาจากห้างใกล้บ้าน',
          when: '19 ธ.ค. 14:30',
          category: 'บิล/ค่าใช้จ่ายประจำเดือน',
          account: 'บัญชีเงินเดือนธนาคาร',
          amount: '-1,234,567.89',
          amountColor: Colors.red,
          icon: Icons.receipt_rounded,
          color: Colors.orange,
          onTap: () {},
        );
    for (final text in const [1.0, 1.3, 2.0]) {
      testWidgets('shows the whole amount on a narrow phone, text x$text',
          (tester) async {
        tester.view
          ..physicalSize = const Size(320, 640)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(page(Center(child: row()), text: text));
        expect(tester.takeException(), isNull);
        final money = tester.getRect(find.text('-1,234,567.89'));
        expect(money.left, greaterThan(0));
        expect(money.right, lessThanOrEqualTo(320));
        final wide = TextPainter(
          text: TextSpan(
              text: '-1,234,567.89',
              style: tester
                  .widget<Text>(find.text('-1,234,567.89'))
                  .style!
                  .merge(const TextStyle(fontFamily: 'Anuphan'))),
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.linear(text),
        )..layout();
        expect(money.width, greaterThanOrEqualTo(wide.width - 1),
            reason: 'nothing of it is cut off');
      });
    }
  });

  testWidgets('the bar at the bottom fits a narrow phone with large text',
      (tester) async {
    tester.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(page(
        Align(
            alignment: Alignment.bottomCenter,
            child: AddBar(onAdd: () {}, onScan: () {})),
        text: 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets("a field's label stays inside the field", (tester) async {
    await tester.pumpWidget(page(const Center(
      child: SizedBox(
        width: 280,
        child: TextField(
          autofocus: true,
          decoration: InputDecoration(labelText: 'ชื่อรายการ'),
        ),
      ),
    )));
    await tester.pumpAndSettle();
    final field = tester.getRect(find.byType(InputDecorator));
    final label = tester.getRect(find.text('ชื่อรายการ'));
    expect(label.top, greaterThanOrEqualTo(field.top));
    expect(label.bottom, lessThan(field.bottom));
  });

  testWidgets('the picked chip says so in words too, not only in colour',
      (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(page(Center(
      child: PickChip(
        label: 'อาหาร',
        icon: Icons.restaurant_rounded,
        color: Colors.orange,
        selected: true,
        onTap: () {},
      ),
    )));
    expect(
        tester.getSemantics(find.byType(PickChip)),
        isSemantics(
            label: 'อาหาร',
            isButton: true,
            isSelected: true,
            hasTapAction: true));
    handle.dispose();
  });
}
