import 'dart:convert';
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
        String account = 'เงินสด',
        bool hidden = false}) =>
    TransactionModel(
      id: 't${_n++}',
      title: 'x',
      amount: amount,
      date: date,
      isExpense: expense,
      category: category,
      paymentMethod: account,
      hiddenFromDashboard: hidden,
    );

final _now = DateTime(2026, 12, 13, 9, 30);
const _accounts = ['เงินสด', 'KBank', 'ไม่ระบุ'];
const _accountColors = {'เงินสด': 0xFF00AA00, 'KBank': 0xFF00CC66};
int _accountColor(String a) => _accountColors[a] ?? 0xFF888888;
int _categoryColor(String c) => c == 'อาหาร' ? 0xFFFF9800 : 0xFF2196F3;

List<WidgetAccount> _build(List<TransactionModel> txs) =>
    HomeWidgetService.build(txs,
        accounts: _accounts,
        accountColor: _accountColor,
        categoryColor: _categoryColor,
        now: _now);

void _publish(List<TransactionModel> txs, int session) =>
    HomeWidgetService.publishSoon(txs,
        session: session,
        accounts: _accounts,
        accountColor: _accountColor,
        categoryColor: _categoryColor);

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

  group('the choices and their rings', () {
    final txs = [
      _tx(1000, DateTime(2026, 11, 30), expense: false), // cash, last month
      _tx(300, DateTime(2026, 12, 2)), // cash, food
      _tx(100, DateTime(2026, 12, 3), category: 'เดินทาง'), // cash, travel
      _tx(5000, DateTime(2026, 12, 1), expense: false, account: 'KBank'),
      _tx(99, DateTime(2026, 12, 5), hidden: true), // hidden: left out
    ];

    test('all accounts first, then every account in order, down to unspecified',
        () {
      final list = _build(txs);
      expect(list.map((a) => a.id),
          [HomeWidgetService.allId, 'เงินสด', 'KBank', 'ไม่ระบุ']);
      expect(list.first.name, 'ทุกบัญชี');
    });

    test('an account used in entries but not in the list is still offered', () {
      final list = _build([...txs, _tx(10, _now, account: 'TrueMoney')]);
      expect(list.last.id, 'TrueMoney');
    });

    test('balances as on the main page', () {
      final list = _build(txs);
      expect(list[0].balanceSatang, 100000 - 30000 - 10000 + 500000);
      expect(list[1].balanceSatang, 100000 - 30000 - 10000);
      expect(list[2].balanceSatang, 500000);
      expect(list[3].balanceSatang, 0);
    });

    test('all accounts: one slice per account by what it gained or lost', () {
      final all = _build(txs).first;
      final month = all.slices['m']!;
      expect(month.map((s) => s.color), [0xFF00AA00, 0xFF00CC66]);
      expect(month[0].share, closeTo(40000 / 540000, 1e-9));
      expect(month[1].share, closeTo(500000 / 540000, 1e-9));
      // The year also counts November.
      expect(all.slices['y']![0].share, closeTo(60000 / 560000, 1e-9));
      // Nothing today.
      expect(all.slices['d'], isEmpty);
    });

    test('one account: its categories this month', () {
      final cash = _build(txs)[1];
      final month = cash.slices['m']!;
      expect(month.map((s) => s.color), [0xFFFF9800, 0xFF2196F3]);
      expect(month[0].share, closeTo(0.75, 1e-9));
      expect(cash.slices['d'], isEmpty);
      // Nothing in the period: no slices (the widget draws a faded ring).
      expect(_build(txs)[3].slices['y'], isEmpty);
    });

    test('the week runs from Monday, across a month end', () {
      // 13 December 2026 is a Sunday: the week began on Monday the 7th.
      final cash = _build([
        _tx(10, DateTime(2026, 12, 7), category: 'เดินทาง'),
        _tx(20, DateTime(2026, 12, 6)),
      ])[1];
      expect(cash.slices['w']!.map((s) => s.color), [0xFF2196F3]);
    });

    test('today only counts today', () {
      final cash = _build([...txs, _tx(5, _now, category: 'เดินทาง')])[1];
      expect(cash.slices['d']!.map((s) => s.color), [0xFF2196F3]);
    });
  });

  group('what the widget stores', () {
    final accounts = _build([_tx(1234.56, DateTime(2026, 12, 2))]);

    test('amounts hidden unless turned on: no figure leaves the app', () {
      final json = HomeWidgetService.payload(accounts,
          show: false, lang: 'th', now: _now);
      final p = jsonDecode(json) as Map;
      for (final a in p['accounts'] as List) {
        expect(a['balance'], '••••');
      }
      expect(json.contains('1,234'), isFalse);
      expect(json.contains('1234'), isFalse);
    });

    test('turned on: baht with satang, minus when negative', () {
      final p = jsonDecode(HomeWidgetService.payload(accounts,
          show: true, lang: 'th', now: _now)) as Map;
      expect((p['accounts'] as List)[1]['balance'], '-฿1,234.56');
      expect(p['pick'], 'วิดเจ็ตนี้แสดงบัญชีไหน');
      expect(p['periodKeys'],
          {'d': '2026-12-13', 'w': '2026-12-07', 'm': '2026-12', 'y': '2026'});
      expect((p['periodLabels'] as Map)['w'], '7 ธ.ค. – 13 ธ.ค.');
      expect((p['periodLabels'] as Map)['m'], 'ธันวาคม');
      expect(p['periodDay'], 'รายวัน');
    });

    test('words follow the app language', () {
      languageNotifier.value = 'en';
      final p = jsonDecode(HomeWidgetService.payload(_build([]),
          show: false, lang: 'en', now: _now)) as Map;
      expect((p['accounts'] as List).first['name'], 'All accounts');
      expect(p['balanceLabel'], 'Balance');
    });
  });

  group('keeping the widget in step', () {
    testWidgets('sends once the list settles, and not again for the same',
        (tester) async {
      final session = HomeWidgetService.openSession();
      final list = [_tx(10, DateTime.now())];
      _publish(list, session);
      _publish(list, session);
      await tester.pump(const Duration(milliseconds: 600));
      expect(calls.where((c) => c.method == 'update'), hasLength(1));
      _publish([...list], session);
      await tester.pump(const Duration(milliseconds: 600));
      expect(calls.where((c) => c.method == 'update'), hasLength(1));
      // A new category changes the ring (amounts are hidden).
      _publish([...list, _tx(5, DateTime.now(), category: 'เดินทาง')], session);
      await tester.pump(const Duration(milliseconds: 600));
      expect(calls.where((c) => c.method == 'update'), hasLength(2));
    });

    testWidgets('amounts show by default; hiding them is kept', (tester) async {
      expect(HomeWidgetService.showAmounts.value, isTrue);
      _publish([_tx(10, DateTime.now())], HomeWidgetService.openSession());
      await tester.pump(const Duration(milliseconds: 600));
      String cash() =>
          ((jsonDecode(calls.last.arguments as String) as Map)['accounts']
              as List)[1]['balance'] as String;
      expect(cash(), '-฿10.00');
      await HomeWidgetService.setShowAmounts(false);
      await tester.pump();
      expect(cash(), '••••');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(HomeWidgetService.showAmountsKey), isFalse);
    });

    testWidgets('after sign-out the page still open cannot put figures back',
        (tester) async {
      final session = HomeWidgetService.openSession();
      _publish([_tx(10, DateTime.now())], session);
      await tester.pump(const Duration(milliseconds: 600));
      calls.clear();
      // Deleting the data empties the list while the page is still open,
      // then sign-out clears the widget...
      _publish([], session);
      await HomeWidgetService.clear();
      // ...and the page sees the empty list again afterwards.
      _publish([], session);
      await tester.pump(const Duration(milliseconds: 600));
      expect(calls.map((c) => c.method), ['clear']);
      // What stays has no figures and no account names.
      final words = calls.single.arguments as String;
      expect(words.contains('accounts'), isFalse);
      // The next person's main page may update it again.
      _publish([_tx(7, DateTime.now())], HomeWidgetService.openSession());
      await tester.pump(const Duration(milliseconds: 600));
      expect(calls.map((c) => c.method), ['clear', 'update']);
    });

    test('signing out of a guest clears the widget and resets the choice',
        () async {
      await HomeWidgetService.setShowAmounts(false);
      await GuestService.signOut();
      expect(calls.map((c) => c.method), contains('clear'));
      expect(HomeWidgetService.showAmounts.value,
          HomeWidgetService.showAmountsByDefault);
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

  group('tapping a widget', () {
    test('opens its account; anything else is ignored', () {
      expect(HomeWidgetService.accountFrom('account:KBank'), 'KBank');
      expect(HomeWidgetService.accountFrom('account:__all__'),
          HomeWidgetService.allId);
      expect(HomeWidgetService.accountFrom('account:'), isNull);
      expect(HomeWidgetService.accountFrom('add'), isNull);
      expect(HomeWidgetService.accountFrom(null), isNull);
    });

    testWidgets('acted on when the page opens and when the app comes back',
        (tester) async {
      final queue = <String?>['KBank', null, HomeWidgetService.allId];
      final seen = <String>[];
      await tester.pumpWidget(WidgetLaunchListener(
        takeOpenAccount: () async => queue.isEmpty ? null : queue.removeAt(0),
        onOpenAccount: seen.add,
        child: const SizedBox(),
      ));
      await tester.pump();
      expect(seen, ['KBank']);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(seen, ['KBank']); // no widget tapped this time
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(seen, ['KBank', HomeWidgetService.allId]);
    });
  });

  test('the account picker refuses widgets that are not ours', () {
    final src = File(
            'android/app/src/main/kotlin/com/example/expense_tracker/DonutWidgetConfigure.kt')
        .readAsStringSync();
    expect(src.contains('widgetId !in ours'), isTrue);
    expect(src.contains('setResult(RESULT_CANCELED)'), isTrue);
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
