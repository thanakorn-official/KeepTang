import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../main.dart' show languageNotifier;
import '../models/transaction_model.dart';
import '../utils/l10n.dart';
import '../utils/money.dart';

/// What the home-screen widget shows, in satang.
@immutable
class WidgetSummary {
  const WidgetSummary({
    required this.month,
    required this.balanceSatang,
    required this.incomeSatang,
    required this.expenseSatang,
  });

  /// The first day of the month the totals are for.
  final DateTime month;

  /// All accounts, as on the main page (entries hidden from it left out).
  final int balanceSatang;

  /// This month, transfers between your own accounts left out.
  final int incomeSatang;
  final int expenseSatang;

  static int _satang(double baht) => (baht * 100).round();

  static WidgetSummary from(Iterable<TransactionModel> all, DateTime now) {
    var balance = 0, income = 0, expense = 0;
    for (final tx in all) {
      if (tx.hiddenFromDashboard) continue;
      final s = _satang(tx.amount);
      balance += tx.isExpense ? -s : s;
      if (tx.category == 'transfer') continue;
      if (tx.date.year != now.year || tx.date.month != now.month) continue;
      if (tx.isExpense) {
        expense += s;
      } else {
        income += s;
      }
    }
    return WidgetSummary(
      month: DateTime(now.year, now.month),
      balanceSatang: balance,
      incomeSatang: income,
      expenseSatang: expense,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is WidgetSummary &&
      other.month == month &&
      other.balanceSatang == balanceSatang &&
      other.incomeSatang == incomeSatang &&
      other.expenseSatang == expenseSatang;

  @override
  int get hashCode =>
      Object.hash(month, balanceSatang, incomeSatang, expenseSatang);
}

/// What a tap on the widget asked for.
enum WidgetAction { add, scan }

/// Keeps the Android home-screen widget in step with the app. The widget
/// never goes online and holds no sign-in: the app hands it ready-made text
/// (in the app's language), and clears it on sign-out. Amounts show as ••••
/// unless the person turns them on in Settings, since anyone who picks the
/// phone up sees the home screen.
class HomeWidgetService {
  HomeWidgetService._();

  static const channel = MethodChannel('keeptang/home_widget');
  static const showAmountsKey = 'widget_show_amounts';
  static const hiddenAmount = '••••';

  static final showAmounts = ValueNotifier<bool>(false);
  static Map<String, String>? _lastSent;
  static WidgetSummary? _lastSummary;
  static Timer? _debounce;

  /// Which main page may update the widget. Signing out closes the session,
  /// so a page still open while its data is deleted cannot put figures
  /// back afterwards (seen on a Pixel 6: ฿0.00 after deleting a guest).
  static int _session = 0;
  static bool _sessionOpen = false;

  /// Called by the main page when it opens; pass the number to
  /// [publishSoon].
  static int openSession() {
    _session++;
    _sessionOpen = true;
    return _session;
  }

  static bool _live(int session) => _sessionOpen && session == _session;

  static bool _listening = false;

  static Future<void> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    showAmounts.value = prefs.getBool(showAmountsKey) ?? false;
    if (!_listening) {
      _listening = true;
      // The widget's words follow the app's language.
      languageNotifier.addListener(() {
        final summary = _lastSummary;
        if (summary != null) _send(summary);
      });
    }
  }

  static Future<void> setShowAmounts(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(showAmountsKey, value);
    showAmounts.value = value;
    final summary = _lastSummary;
    if (summary != null) await _send(summary);
  }

  static String _amount(int satang, bool show) {
    if (!show) return hiddenAmount;
    final sign = satang < 0 ? '-' : '';
    return '$sign${Money.symbol}${NumberFormat('#,##0.00').format(satang.abs() / 100)}';
  }

  /// The texts the widget shows.
  @visibleForTesting
  static Map<String, String> payload(
    WidgetSummary s, {
    required bool show,
    required String lang,
    required DateTime now,
  }) =>
      {
        'title': T.get('appTitle'),
        'month': DateFormat('MMMM', lang).format(s.month),
        'expenseLabel': T.get('widgetExpense'),
        'expense': _amount(s.expenseSatang, show),
        'incomeLabel': T.get('widgetIncome'),
        'income': _amount(s.incomeSatang, show),
        'balanceLabel': T.get('widgetBalance'),
        'balance': _amount(s.balanceSatang, show),
        'add': T.get('widgetAdd'),
        'scan': T.get('widgetScan'),
        'updated': T
            .get('widgetUpdated')
            .replaceAll('{time}', DateFormat('d MMM HH:mm', lang).format(now)),
      };

  /// Called with every new list of entries on the main page; sends at most
  /// one update per half second, and only when the numbers changed.
  static void publishSoon(List<TransactionModel> all, {required int session}) {
    if (!_live(session)) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (!_live(session)) return;
      final summary = WidgetSummary.from(all, DateTime.now());
      if (summary == _lastSummary && _lastSent != null) return;
      _send(summary);
    });
  }

  static Future<void> _send(WidgetSummary summary) async {
    _lastSummary = summary;
    final data = payload(summary,
        show: showAmounts.value,
        lang: languageNotifier.value,
        now: DateTime.now());
    _lastSent = data;
    try {
      await channel.invokeMethod<void>('update', data);
    } catch (_) {
      // No widget support here (tests, other platforms): nothing to show.
    }
  }

  /// Back to "open KeepTang to start": nothing of this person stays on the
  /// home screen after signing out or deleting their data. "Show amounts"
  /// goes back to off, so whoever signs in next on this phone chooses again.
  static Future<void> clear() async {
    _sessionOpen = false;
    _session++;
    _debounce?.cancel();
    _lastSent = null;
    _lastSummary = null;
    showAmounts.value = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(showAmountsKey);
    } catch (_) {}
    try {
      await channel.invokeMethod<void>('clear', {
        'title': T.get('appTitle'),
        'empty': T.get('widgetEmpty'),
      });
    } catch (_) {}
  }

  /// The button tapped on the widget to open the app, if any (once).
  static Future<WidgetAction?> takeAction() async {
    try {
      final name = await channel.invokeMethod<String>('takeAction');
      return actionFrom(name);
    } catch (_) {
      return null;
    }
  }

  @visibleForTesting
  static WidgetAction? actionFrom(String? name) => switch (name) {
        'add' => WidgetAction.add,
        'scan' => WidgetAction.scan,
        _ => null,
      };

  @visibleForTesting
  static void resetForTest() {
    _debounce?.cancel();
    _lastSent = null;
    _lastSummary = null;
    _sessionOpen = false;
    showAmounts.value = false;
  }
}
