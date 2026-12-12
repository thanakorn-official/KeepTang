import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:keeptang/main.dart';
import 'package:keeptang/models/transaction_model.dart';
import 'package:keeptang/services/guest_service.dart';
import 'package:keeptang/services/home_widget_service.dart';
import 'package:keeptang/widgets/widget_launch_listener.dart';
import 'package:shared_preferences/shared_preferences.dart';

var _n = 0;
TransactionModel _tx(double amount, DateTime date,
        {bool expense = true,
        String category = 'อาหาร',
        bool hidden = false}) =>
    TransactionModel(
      id: 't${_n++}',
      title: 'x',
      amount: amount,
      date: date,
      isExpense: expense,
      category: category,
      hiddenFromDashboard: hidden,
    );

final _now = DateTime(2026, 12, 12, 14, 5);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <MethodCall>[];

  setUpAll(() async {
    await initializeDateFormatting('th');
    await initializeDateFormatting('en');
  });

  setUp(() {
    languageNotifier.value = 'th';
    calls.clear();
    HomeWidgetService.resetForTest();
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(HomeWidgetService.channel, (call) async {
      calls.add(call);
      return null;
    });
  });

  group('the numbers', () {
    test('balance as on the main page; this month without transfers', () {
      final s = WidgetSummary.from([
        _tx(1000, DateTime(2026, 11, 30), expense: false), // last month
        _tx(250.5, DateTime(2026, 12, 1)),
        _tx(3000, DateTime(2026, 12, 10), expense: false),
        // A transfer's two legs: in the balance (they cancel), not in totals.
        _tx(500, DateTime(2026, 12, 11), category: 'transfer'),
        _tx(500, DateTime(2026, 12, 11), category: 'transfer', expense: false),
        // Hidden from the main page: left out everywhere.
        _tx(99, DateTime(2026, 12, 12), hidden: true),
      ], _now);
      expect(s.month, DateTime(2026, 12));
      expect(s.balanceSatang, 100000 - 25050 + 300000);
      expect(s.incomeSatang, 300000);
      expect(s.expenseSatang, 25050);
    });
  });

  group('what the widget shows', () {
    final summary = WidgetSummary(
      month: DateTime(2026, 12),
      balanceSatang: -123456,
      incomeSatang: 300000,
      expenseSatang: 25050,
    );

    test('amounts are hidden unless turned on: no figure leaves the app', () {
      final p = HomeWidgetService.payload(summary,
          show: false, lang: 'th', now: _now);
      expect(p['balance'], '••••');
      expect(p['income'], '••••');
      expect(p['expense'], '••••');
      final all = p.values.join(' ');
      for (final figure in ['1,234', '3,000', '250', '1234', '3000']) {
        expect(all.contains(figure), isFalse, reason: figure);
      }
    });

    test('turned on: baht with satang, minus for a negative balance', () {
      final p =
          HomeWidgetService.payload(summary, show: true, lang: 'th', now: _now);
      expect(p['balance'], '-฿1,234.56');
      expect(p['income'], '฿3,000.00');
      expect(p['expense'], '฿250.50');
      expect(p['month'], 'ธันวาคม');
      expect(p['add'], 'เพิ่มรายการ');
      expect(p['updated'], 'อัปเดต 12 ธ.ค. 14:05');
    });

    test('words follow the app language', () {
      languageNotifier.value = 'en';
      final p = HomeWidgetService.payload(summary,
          show: false, lang: 'en', now: _now);
      expect(p['month'], 'December');
      expect(p['scan'], 'Scan slips');
      expect(p['title'], 'KeepTang');
    });
  });

  group('keeping the widget in step', () {
    testWidgets('sends once the list settles, and not again for the same',
        (tester) async {
      final session = HomeWidgetService.openSession();
      final list = [_tx(10, DateTime.now())];
      HomeWidgetService.publishSoon(list, session: session);
      HomeWidgetService.publishSoon(list, session: session);
      await tester.pump(const Duration(milliseconds: 600));
      expect(calls.where((c) => c.method == 'update'), hasLength(1));
      HomeWidgetService.publishSoon([...list], session: session);
      await tester.pump(const Duration(milliseconds: 600));
      expect(calls.where((c) => c.method == 'update'), hasLength(1));
      HomeWidgetService.publishSoon([...list, _tx(5, DateTime.now())],
          session: session);
      await tester.pump(const Duration(milliseconds: 600));
      expect(calls.where((c) => c.method == 'update'), hasLength(2));
    });

    testWidgets('turning amounts on sends them; the choice is kept',
        (tester) async {
      HomeWidgetService.publishSoon([_tx(10, DateTime.now())],
          session: HomeWidgetService.openSession());
      await tester.pump(const Duration(milliseconds: 600));
      expect((calls.last.arguments as Map)['expense'], '••••');
      await HomeWidgetService.setShowAmounts(true);
      expect((calls.last.arguments as Map)['expense'], '฿10.00');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(HomeWidgetService.showAmountsKey), isTrue);
    });

    testWidgets('after sign-out the page still open cannot put figures back',
        (tester) async {
      final session = HomeWidgetService.openSession();
      HomeWidgetService.publishSoon([_tx(10, DateTime.now())],
          session: session);
      await tester.pump(const Duration(milliseconds: 600));
      calls.clear();
      // Deleting the data empties the list while the page is still open,
      // then sign-out clears the widget...
      HomeWidgetService.publishSoon([], session: session);
      await HomeWidgetService.clear();
      // ...and the page sees the empty list again afterwards.
      HomeWidgetService.publishSoon([], session: session);
      await tester.pump(const Duration(milliseconds: 600));
      expect(calls.map((c) => c.method), ['clear']);
      // The next person's main page may update it again.
      HomeWidgetService.publishSoon([_tx(7, DateTime.now())],
          session: HomeWidgetService.openSession());
      await tester.pump(const Duration(milliseconds: 600));
      expect(calls.map((c) => c.method), ['clear', 'update']);
    });

    test('signing out of a guest clears the widget and hides amounts again',
        () async {
      await HomeWidgetService.setShowAmounts(true);
      await GuestService.signOut();
      expect(calls.map((c) => c.method), contains('clear'));
      expect(HomeWidgetService.showAmounts.value, isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(HomeWidgetService.showAmountsKey), isNull);
    });

    test('opening the app with nobody signed in clears it', () {
      final src = File('lib/screens/splash_screen.dart').readAsStringSync();
      final guard = src.indexOf('if (!_openWorkspace) {');
      expect(guard, isNot(-1));
      final block = src.substring(guard, src.indexOf('}', guard));
      expect(block.contains('HomeWidgetService.clear()'), isTrue);
    });

    test('email sign-out and account deletion clear it too', () {
      final src = File('lib/services/account_service.dart').readAsStringSync();
      for (final fn in ['signOut()', 'deleteCurrentAccount(']) {
        final body = src.substring(src.indexOf('static Future<void> $fn'));
        final end = body.indexOf('\n  }');
        expect(body.substring(0, end).contains('HomeWidgetService.clear()'),
            isTrue,
            reason: fn);
      }
    });
  });

  group('buttons on the widget', () {
    test('only known actions', () {
      expect(HomeWidgetService.actionFrom('add'), WidgetAction.add);
      expect(HomeWidgetService.actionFrom('scan'), WidgetAction.scan);
      expect(HomeWidgetService.actionFrom('rm -rf'), isNull);
      expect(HomeWidgetService.actionFrom(null), isNull);
    });

    testWidgets('acted on when the page opens and when the app comes back',
        (tester) async {
      final queue = <WidgetAction?>[WidgetAction.add, null, WidgetAction.scan];
      final seen = <WidgetAction>[];
      await tester.pumpWidget(WidgetLaunchListener(
        takeAction: () async => queue.isEmpty ? null : queue.removeAt(0),
        onAction: seen.add,
        child: const SizedBox(),
      ));
      await tester.pump();
      expect(seen, [WidgetAction.add]);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(seen, [WidgetAction.add]); // nothing tapped this time
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(seen, [WidgetAction.add, WidgetAction.scan]);
    });
  });

  test('Settings builds its whole page so the tour keeps all 4 stops', () {
    // The widget section pushed Help below the part a list builds ahead,
    // and the Settings tour silently dropped to 3 stops (seen on a Pixel 6).
    final src = File('lib/screens/settings_screen.dart').readAsStringSync();
    final list = src.substring(src.indexOf(': ListView('));
    final extent =
        RegExp(r'ScrollCacheExtent\.pixels\((\d+)\)').firstMatch(list);
    expect(extent, isNotNull);
    expect(int.parse(extent!.group(1)!), greaterThanOrEqualTo(3000));
    expect(
        list.indexOf('scrollCacheExtent') < list.indexOf('children:'), isTrue);
  });
}
