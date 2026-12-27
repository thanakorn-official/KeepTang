import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/transaction_model.dart';
import 'data_export_service.dart';
import 'noah_bridge_stub.dart'
    if (dart.library.js_interop) 'noah_bridge_web.dart' as bridge;

/// Where sending to NOAH stands, for the line under the switch.
enum NoahSyncState { off, waiting, sent, away }

/// Sends the entries to NOAH, the program on the same computer that sums
/// them up, so that they need no file. Only in KeepTang for Windows, only
/// on the same computer, and one way: nothing comes back. With a linked
/// account it goes by itself until the person switches it off; without one,
/// only after they switched it on. What goes is what a summary needs (name, amount, date, category); accounts,
/// reference numbers and notes stay here, and so do entries that do not
/// count (hidden ones, transfers between own accounts, balance fills).
class NoahSyncService {
  NoahSyncService._();

  static const enabledKey = 'noah_sync';
  static const _pause = Duration(seconds: 3);
  static const _retry = Duration(minutes: 1);

  static bool get available => _reachable ?? bridge.noahReachable;

  static final state = ValueNotifier<NoahSyncState>(NoahSyncState.off);
  static bool get enabled => state.value != NoahSyncState.off;

  static bool? _reachable;
  static Future<bool> Function(String) _door = bridge.sendToNoah;
  static List<TransactionModel>? _entries;
  static List<TransactionModel>? _taken;
  static Timer? _timer;
  static bool Function() _linked = _nobody;
  static bool _nobody() => false;

  /// Whether the person used the switch. Taken as yes until it is read, so
  /// that nothing goes against a choice that is not known yet.
  static bool _chosen = true;

  /// Grows when the switch goes off, so that an answer still on its way
  /// changes nothing.
  static int _round = 0;

  static Future<void> loadSettings() async {
    if (!available) return;
    final prefs = await SharedPreferences.getInstance();
    final choice = prefs.getBool(enabledKey);
    _chosen = choice != null;
    if (choice ?? false) {
      state.value = NoahSyncState.waiting;
      _soon(Duration.zero);
    }
  }

  static Future<void> setEnabled(bool value) async {
    _chosen = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(enabledKey, value);
    _stop();
    if (value) {
      state.value = NoahSyncState.waiting;
      _soon(Duration.zero);
    }
  }

  /// Called with every list of entries the main page shows. The same list
  /// means nothing changed. [linked] says whether they belong to an account
  /// the person signed in to; it is asked again before anything goes.
  static void publishSoon(List<TransactionModel> all,
      {bool Function() linked = _nobody}) {
    _linked = linked;
    if (!available || identical(all, _entries)) return;
    _entries = all;
    if (enabled || (!_chosen && linked())) _soon(_pause);
  }

  /// After signing out or deleting the data: nothing more goes, and whoever
  /// signs in next starts without this person's choice.
  static Future<void> clear() async {
    _stop();
    _entries = null;
    if (!available) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(enabledKey);
      _chosen = false;
    } catch (_) {}
  }

  static void _stop() {
    _round++;
    _timer?.cancel();
    _taken = null;
    state.value = NoahSyncState.off;
  }

  static void _soon(Duration wait) {
    _timer?.cancel();
    _timer = Timer(wait, _send);
  }

  static Future<void> _send() async {
    final entries = _entries;
    final round = _round;
    if (!enabled && !_chosen && _linked()) state.value = NoahSyncState.waiting;
    if (!enabled || entries == null || identical(entries, _taken)) return;
    var took = false;
    try {
      took = await _door(payload(entries, DateTime.now()));
    } catch (error) {
      // Only the error type: never data.
      debugPrint('NOAH sync failed: ${error.runtimeType}');
    }
    if (round != _round) return;
    state.value = took ? NoahSyncState.sent : NoahSyncState.away;
    if (took) {
      _taken = entries;
    } else if (!(_timer?.isActive ?? false)) {
      _soon(_retry);
    }
  }

  /// The layout of "download my data", with less in it.
  @visibleForTesting
  static String payload(List<TransactionModel> entries, DateTime now) {
    final rows = [
      for (final tx in entries)
        if (!tx.hiddenFromDashboard &&
            !tx.isBalanceFill &&
            tx.transferId.isEmpty)
          {
            'title': tx.title,
            'amount': tx.amount,
            'date': tx.date.toIso8601String(),
            'isExpense': tx.isExpense ? 1 : 0,
            'category': tx.category,
          },
    ];
    return jsonEncode({
      'app': 'KeepTang',
      'format': DataExport.jsonVersion,
      'exportedAt': now.toIso8601String(),
      'transactionCount': rows.length,
      'transactions': rows,
    });
  }

  @visibleForTesting
  static void useForTest(Future<bool> Function(String)? door) {
    _stop();
    _entries = null;
    _linked = _nobody;
    _chosen = true;
    _reachable = door == null ? null : true;
    _door = door ?? bridge.sendToNoah;
  }
}
