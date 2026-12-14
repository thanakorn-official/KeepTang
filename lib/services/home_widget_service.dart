import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../main.dart' show languageNotifier;
import '../models/transaction_model.dart';
import '../utils/l10n.dart';
import '../utils/money.dart';

/// One piece of the widget's ring: its share of the ring and its colour.
@immutable
class WidgetSlice {
  const WidgetSlice(this.share, this.color);
  final double share;
  final int color;
}

/// What one choice in the widget's account list shows: "all accounts" or a
/// single account, down to "unspecified".
@immutable
class WidgetAccount {
  const WidgetAccount({
    required this.id,
    required this.name,
    required this.color,
    required this.balanceSatang,
    required this.slices,
  });

  /// [HomeWidgetService.allId] or the account's name.
  final String id;
  final String name;
  final int color;
  final int balanceSatang;

  /// The ring for each period a widget can show: 'd' today, 'w' this week
  /// (from Monday, as the list groups it), 'm' this month, 'y' this year.
  final Map<String, List<WidgetSlice>> slices;
}

/// Keeps the Android home-screen widget (a 2×2 ring like the main page's)
/// in step with the app. Each widget shows the account chosen when it was
/// added. The widget never goes online and holds no sign-in: the app hands
/// it ready-made text and shares of the ring, and clears it on sign-out.
/// Amounts show unless the person hides them as •••• in Settings, since
/// anyone who picks the phone up sees the home screen.
class HomeWidgetService {
  HomeWidgetService._();

  static const channel = MethodChannel('keeptang/home_widget');
  static const showAmountsKey = 'widget_show_amounts';
  static const hiddenAmount = '••••';
  static const allId = '__all__';
  static const _allColor = 0xFF0A84FF;

  /// On unless the person hides them in Settings (asked for on 2026-12-13).
  static const showAmountsByDefault = true;
  static final showAmounts = ValueNotifier<bool>(showAmountsByDefault);
  static String? _lastSent;
  static _Inputs? _lastInputs;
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
    showAmounts.value = prefs.getBool(showAmountsKey) ?? showAmountsByDefault;
    if (!_listening) {
      _listening = true;
      // The widget's words follow the app's language.
      languageNotifier.addListener(_resend);
    }
  }

  static void _resend() {
    final inputs = _lastInputs;
    if (inputs != null) _send(inputs, force: true);
  }

  static Future<void> setShowAmounts(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(showAmountsKey, value);
    showAmounts.value = value;
    _resend();
  }

  static int _satang(double baht) => (baht * 100).round();

  static List<WidgetSlice> _shares(List<(int, int)> parts) {
    final total = parts.fold<int>(0, (a, p) => a + p.$2);
    if (total <= 0) return const [];
    return [
      for (final p in parts)
        if (p.$2 > 0) WidgetSlice(p.$2 / total, p.$1),
    ];
  }

  static const periods = ['d', 'w', 'm', 'y'];

  static DateTime _monday(DateTime d) =>
      DateTime(d.year, d.month, d.day - (d.weekday - 1));

  /// Whether [date] falls in the day, month or year that [now] is in.
  static bool _inPeriod(DateTime date, DateTime now, String period) {
    if (period == 'w') return _monday(date) == _monday(now);
    return date.year == now.year &&
        (period == 'y' || date.month == now.month) &&
        (period != 'd' || date.day == now.day);
  }

  /// "All accounts" (one slice per account, by the size of what it gained or
  /// lost in the period) and then every account in the order the person
  /// arranged them (its categories in the period). The balance is always the
  /// current one. Entries hidden from the main page are left out, as there.
  static List<WidgetAccount> build(
    Iterable<TransactionModel> all, {
    required List<String> accounts,
    required int Function(String account) accountColor,
    required int Function(String category) categoryColor,
    required DateTime now,
  }) {
    final shown = all.where((tx) => !tx.hiddenFromDashboard).toList();
    final names = [...accounts];
    for (final tx in shown) {
      if (!names.contains(tx.paymentMethod)) names.add(tx.paymentMethod);
    }
    int signed(TransactionModel tx) =>
        tx.isExpense ? -_satang(tx.amount) : _satang(tx.amount);
    final balances = <String, int>{for (final n in names) n: 0};
    for (final tx in shown) {
      balances[tx.paymentMethod] = balances[tx.paymentMethod]! + signed(tx);
    }
    final total = balances.values.fold<int>(0, (a, b) => a + b);
    final out = <WidgetAccount>[
      WidgetAccount(
        id: allId,
        name: T.get('allAccounts'),
        color: _allColor,
        balanceSatang: total,
        slices: {
          for (final p in periods)
            p: _shares([
              for (final n in names)
                (
                  accountColor(n),
                  shown
                      .where((tx) =>
                          tx.paymentMethod == n && _inPeriod(tx.date, now, p))
                      .fold<int>(0, (a, tx) => a + signed(tx))
                      .abs()
                ),
            ]),
        },
      ),
    ];
    List<WidgetSlice> categories(String account, String period) {
      final byCategory = <String, int>{};
      for (final tx in shown) {
        if (tx.paymentMethod != account) continue;
        if (!_inPeriod(tx.date, now, period)) continue;
        byCategory[tx.category] =
            (byCategory[tx.category] ?? 0) + _satang(tx.amount);
      }
      return _shares([
        for (final e in byCategory.entries) (categoryColor(e.key), e.value),
      ]);
    }

    for (final n in names) {
      out.add(WidgetAccount(
        id: n,
        name: n,
        color: accountColor(n),
        balanceSatang: balances[n]!,
        slices: {for (final p in periods) p: categories(n, p)},
      ));
    }
    return out;
  }

  static String _amount(int satang, bool show) {
    if (!show) return hiddenAmount;
    final sign = satang < 0 ? '-' : '';
    return '$sign${Money.symbol}${NumberFormat('#,##0.00').format(satang.abs() / 100)}';
  }

  /// The words of the widget and its settings, in the app's language.
  static Map<String, String> _words() => {
        'title': T.get('appTitle'),
        'pick': T.get('widgetPickAccount'),
        'empty': T.get('widgetEmpty'),
        'pickPeriod': T.get('widgetPeriod'),
        'periodDay': T.get('widgetDaily'),
        'periodWeek': T.get('weekly'),
        'account': T.get('widgetAccount'),
        'settings': T.get('widgetSettings'),
        'periodMonth': T.get('widgetMonthly'),
        'periodYear': T.get('widgetYearly'),
        'pickTheme': T.get('widgetBackground'),
        'light': T.get('widgetLight'),
        'dark': T.get('widgetDark'),
        'opacity': T.get('widgetOpacity'),
        'save': T.get('save'),
        'cancel': T.get('cancel'),
      };

  /// What the widget stores (JSON): words in the app's language, the day,
  /// month and year its rings are for, and per account its name, colour,
  /// balance text and rings.
  @visibleForTesting
  static String payload(List<WidgetAccount> accounts,
          {required bool show, required String lang, required DateTime now}) =>
      jsonEncode({
        ..._words(),
        'balanceLabel': T.get('widgetBalance'),
        // The widget drops a ring whose day, month or year has passed.
        'periodKeys': {
          'd': DateFormat('yyyy-MM-dd', 'en').format(now),
          'w': DateFormat('yyyy-MM-dd', 'en').format(_monday(now)),
          'm': DateFormat('yyyy-MM', 'en').format(now),
          'y': DateFormat('yyyy', 'en').format(now),
        },
        'periodLabels': {
          'd': DateFormat('d MMM', lang).format(now),
          'w': '${DateFormat('d MMM', lang).format(_monday(now))} – '
              '${DateFormat('d MMM', lang).format(DateTime(_monday(now).year, _monday(now).month, _monday(now).day + 6))}',
          'm': DateFormat('MMMM', lang).format(now),
          'y': DateFormat('yyyy', lang).format(now),
        },
        'accounts': [
          for (final a in accounts)
            {
              'id': a.id,
              'name': a.name,
              'color': a.color,
              'balance': _amount(a.balanceSatang, show),
              'slices': {
                for (final e in a.slices.entries)
                  e.key: [
                    for (final s in e.value)
                      [double.parse(s.share.toStringAsFixed(4)), s.color],
                  ],
              },
            },
        ],
      });

  /// Called with every new list of entries on the main page; sends at most
  /// one update per half second, and only when something changed.
  static void publishSoon(
    List<TransactionModel> all, {
    required int session,
    required List<String> accounts,
    required int Function(String account) accountColor,
    required int Function(String category) categoryColor,
  }) {
    if (!_live(session)) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (!_live(session)) return;
      _send(_Inputs(all, accounts, accountColor, categoryColor));
    });
  }

  static Future<void> _send(_Inputs inputs, {bool force = false}) async {
    _lastInputs = inputs;
    final now = DateTime.now();
    final data = payload(
        build(inputs.all,
            accounts: inputs.accounts,
            accountColor: inputs.accountColor,
            categoryColor: inputs.categoryColor,
            now: now),
        show: showAmounts.value,
        lang: languageNotifier.value,
        now: now);
    if (!force && data == _lastSent) return;
    _lastSent = data;
    try {
      await channel.invokeMethod<void>('update', data);
    } catch (_) {
      // No widget support here (tests, other platforms): nothing to show.
    }
  }

  /// Back to "open KeepTang to start": nothing of this person stays on the
  /// home screen after signing out or deleting their data. "Show amounts"
  /// goes back to the default, so whoever signs in next chooses again.
  static Future<void> clear() async {
    _sessionOpen = false;
    _session++;
    _debounce?.cancel();
    _lastSent = null;
    _lastInputs = null;
    showAmounts.value = showAmountsByDefault;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(showAmountsKey);
    } catch (_) {}
    try {
      await channel.invokeMethod<void>('clear', jsonEncode(_words()));
    } catch (_) {}
  }

  /// The account of the widget tapped to open the app, if any (once).
  static Future<String?> takeOpenAccount() async {
    try {
      return accountFrom(await channel.invokeMethod<String>('takeAction'));
    } catch (_) {
      return null;
    }
  }

  @visibleForTesting
  static String? accountFrom(String? action) =>
      action != null && action.startsWith('account:') && action.length > 8
          ? action.substring(8)
          : null;

  @visibleForTesting
  static void resetForTest() {
    _debounce?.cancel();
    _lastSent = null;
    _lastInputs = null;
    _sessionOpen = false;
    showAmounts.value = showAmountsByDefault;
  }
}

class _Inputs {
  _Inputs(this.all, this.accounts, this.accountColor, this.categoryColor);
  final List<TransactionModel> all;
  final List<String> accounts;
  final int Function(String) accountColor;
  final int Function(String) categoryColor;
}
