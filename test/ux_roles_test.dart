import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/main.dart' show languageNotifier;
import 'package:keeptang/utils/account_style.dart';
import 'package:keeptang/utils/app_theme.dart';
import 'package:keeptang/utils/category_style.dart';
import 'package:keeptang/utils/money.dart';
import 'package:keeptang/utils/readable.dart';
import 'package:keeptang/utils/shown_name.dart';
import 'package:keeptang/widgets/account_credit_card.dart';
import 'package:keeptang/widgets/focus_frame.dart';
import 'package:keeptang/widgets/kind_tabs.dart';

/// What different people need from the same screens: large text, a keyboard
/// instead of a finger, another language, and colours that can be read.
void main() {
  tearDown(() => languageNotifier.value = 'th');

  Widget app(Widget child, {double scale = 1}) => MaterialApp(
        theme: AppThemes.lightTheme(),
        builder: (context, page) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: FocusFrame(child: page!),
        ),
        home: Scaffold(body: Center(child: child)),
      );

  test('white text on any account colour reaches 4.5:1', () {
    for (final c in accountColorChoices) {
      expect(Readable.contrast(Colors.white, Readable.underWhite(c)),
          greaterThanOrEqualTo(4.5),
          reason: '$c');
    }
  });

  test('labels on the chart reach 4.5:1 on every colour', () {
    for (final c in accountColorChoices) {
      expect(Readable.contrast(Readable.inkOn(c), c), greaterThanOrEqualTo(4.5),
          reason: '$c');
    }
  });

  test('buttons and amounts can be read in every accent, light and dark', () {
    for (var i = 0; i < AppThemes.accents.length; i++) {
      for (final theme in [AppThemes.lightTheme(i), AppThemes.darkTheme(i)]) {
        final s = theme.colorScheme;
        final reason = 'accent $i ${theme.brightness}';
        expect(Readable.contrast(s.onPrimary, s.primary),
            greaterThanOrEqualTo(4.5),
            reason: reason);
        for (final ink in [
          Readable.income(theme.brightness),
          Readable.expense(theme.brightness)
        ]) {
          // On the card, and on the total's own tint (10% of the colour).
          final tint =
              Color.alphaBlend(ink.withValues(alpha: .10), theme.cardColor);
          expect(Readable.contrast(ink, theme.cardColor),
              greaterThanOrEqualTo(4.5),
              reason: reason);
          expect(Readable.contrast(ink, tint), greaterThanOrEqualTo(4.5),
              reason: reason);
        }
      }
    }
  });

  test('the app\'s own names follow the language, the user\'s never change',
      () {
    languageNotifier.value = 'en';
    expect(shownName('อาหาร'), 'Food');
    expect(shownName('ไม่ระบุ'), 'Unspecified');
    expect(shownName('ค่าหอ'), 'ค่าหอ');
    languageNotifier.value = 'th';
    expect(shownName('อาหาร'), 'อาหาร');
    expect(shownName('Food'), 'อาหาร');
    expect(shownName('KBank'), 'KBank');
  });

  test('the usual accounts start with colours that differ', () {
    const names = [
      'เงินสด',
      'KBank',
      'SCB',
      'TrueMoney',
      'พร้อมเพย์',
      'ไม่ระบุ'
    ];
    expect(names.map(CategoryStyle.paymentColor).toSet(), hasLength(6));
    expect(CategoryStyle.paymentColor('Cash'),
        CategoryStyle.paymentColor('เงินสด'));
    expect(CategoryStyle.paymentColor('กระปุก'),
        CategoryStyle.paymentColor('กระปุก'));
  });

  test('short amounts keep their satang and their commas', () {
    expect(Money.short(18500), '฿185');
    expect(Money.short(184575), '฿1,845.75');
    expect(Money.short(3200000), '฿32,000');
    expect(Money.short(-41425), '-฿414.25');
  });

  for (final scale in const [1.0, 1.5, 2.0]) {
    testWidgets('an account card shows its whole balance at ${scale}x text',
        (tester) async {
      await tester.pumpWidget(app(
          const SizedBox(
            width: 380,
            child: AccountCreditCard(
              name: 'KBank',
              icon: Icons.account_balance_rounded,
              color: Colors.green,
              balanceLabel: '฿129,567.50',
              caption: 'ยอดคงเหลือปัจจุบัน',
              footnote: '19 รายการ',
            ),
          ),
          scale: scale));
      expect(tester.takeException(), isNull);
      final card = tester.getRect(find.byType(AccountCreditCard));
      final balance = tester.getRect(find.text('฿129,567.50'));
      expect(balance.bottom, lessThanOrEqualTo(card.bottom - 8));
    });
  }

  testWidgets('the kind tabs keep their words whole at 2x text',
      (tester) async {
    await tester.pumpWidget(app(
        SizedBox(
            width: 376,
            child: KindTabs(kind: TxKind.expense, onChanged: (_) {})),
        scale: 2));
    expect(find.byIcon(Icons.arrow_upward_rounded), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('kinds can be chosen with the keyboard alone', (tester) async {
    final seen = <TxKind>[];
    await tester.pumpWidget(app(SizedBox(
        width: 376,
        child: KindTabs(kind: TxKind.expense, onChanged: seen.add))));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(seen, [TxKind.income]);
  });

  testWidgets('a frame marks the control the keyboard is on, never a touch',
      (tester) async {
    await tester.pumpWidget(app(FilledButton(
        autofocus: false, onPressed: () {}, child: const Text('go'))));
    final frame = find.descendant(
        of: find.byType(FocusFrame),
        matching: find.byWidgetPredicate((w) =>
            w is CustomPaint &&
            w.painter.runtimeType.toString() == '_FramePainter'));
    final at = tester.getRect(find.byType(FilledButton)).inflate(2);
    expect(frame, isNot(paints..rrect()));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 20));
    expect(
        frame,
        paints
          ..rrect(
              rrect: RRect.fromRectAndRadius(at, const Radius.circular(12))));
    await tester.tap(find.byType(FilledButton));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 20));
    expect(frame, isNot(paints..rrect()));
  });
}
