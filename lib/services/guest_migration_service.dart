import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../utils/money.dart';
import 'account_service.dart';
import 'slips/duplicate_detector.dart';
import 'guest_service.dart';

typedef TxMap = Map<String, Map<String, dynamic>>;

/// What will be copied and what is skipped because the account already holds
/// an equivalent record.
class MigrationPlan {
  const MigrationPlan({
    required this.toCopy,
    required this.alreadyPresent,
    required this.duplicates,
  });
  final TxMap toCopy;

  /// Same document id already exists in the destination (a retried migration).
  final List<String> alreadyPresent;

  /// Different id but the same real-world transaction.
  final List<String> duplicates;
}

class MigrationPlanner {
  MigrationPlanner._();

  static String _fingerprint(Map<String, dynamic> d) {
    final ref = DuplicateDetector.normalizeReference(
        (d['referenceNumber'] ?? d['transactionNo'])?.toString());
    final amount = Money.fromBaht((d['amount'] as num?) ?? 0);
    if (ref.length >= 6) return 'ref:$ref:$amount';
    return 'row:$amount:${d['date']}:${d['title']}:${d['paymentMethod']}:${d['isExpense']}';
  }

  static MigrationPlan plan(TxMap source, TxMap destination) {
    // How many of each record the account holds that did not come from this
    // guest under the same id. Each one can stand for one guest entry only,
    // so look-alike guest entries are all moved, and running the move again
    // brings back any that an earlier run left behind.
    final unmatched = <String, int>{};
    for (final e in destination.entries) {
      if (source.containsKey(e.key)) continue;
      final p = _fingerprint(e.value);
      unmatched[p] = (unmatched[p] ?? 0) + 1;
    }
    final toCopy = <String, Map<String, dynamic>>{};
    final present = <String>[];
    final duplicates = <String>[];
    for (final entry in source.entries) {
      if (destination.containsKey(entry.key)) {
        present.add(entry.key);
        continue;
      }
      // Only a record the ACCOUNT already holds is skipped. Two guest
      // entries that look alike (same amount, title and minute: a time
      // typed by hand has no seconds) are two real entries, and both move.
      final print = _fingerprint(entry.value);
      final left = unmatched[print] ?? 0;
      if (left > 0) {
        unmatched[print] = left - 1;
        duplicates.add(entry.key);
        continue;
      }
      toCopy[entry.key] = entry.value;
    }
    return MigrationPlan(
        toCopy: toCopy, alreadyPresent: present, duplicates: duplicates);
  }

  static const _listKeys = {'app_categories_list', 'app_payments_list'};
  static const _mapKeys = {
    'app_category_icon_codes',
    'app_category_color_values',
    'app_payment_icon_codes',
    'app_category_kinds',
    'app_payment_color_values',
  };
  static const _idListKeys = {
    'app_payment_accounts_v2',
    'app_balance_ledger_v2'
  };

  /// Merges guest settings into the account's. Existing account values win
  /// on conflict; nothing the account already has is removed.
  static Map<String, String> mergeSettings(
    Map<String, String> guest,
    Map<String, String> member, {
    required String memberScope,
  }) {
    final out = {...member};
    for (final key in {...guest.keys}) {
      final g = guest[key]!;
      final m = member[key];
      if (m == null) {
        out[key] = _idListKeys.contains(key) ? _rescope(g, memberScope) : g;
        continue;
      }
      try {
        if (_listKeys.contains(key)) {
          final merged = <dynamic>[...jsonDecode(m) as List];
          for (final item in jsonDecode(g) as List) {
            if (!merged.contains(item)) merged.add(item);
          }
          out[key] = jsonEncode(merged);
        } else if (_mapKeys.contains(key)) {
          out[key] = jsonEncode({
            ...jsonDecode(g) as Map,
            ...jsonDecode(m) as Map,
          });
        } else if (_idListKeys.contains(key)) {
          final merged = <String, dynamic>{};
          for (final item in jsonDecode(m) as List) {
            merged['${(item as Map)['id']}'] = item;
          }
          for (final item in jsonDecode(_rescope(g, memberScope)) as List) {
            merged.putIfAbsent('${(item as Map)['id']}', () => item);
          }
          out[key] = jsonEncode(merged.values.toList());
        }
      } catch (_) {
        // Unparseable on either side: keep the account's value untouched.
      }
    }
    return out;
  }

  static String _rescope(String json, String scope) {
    try {
      final list = (jsonDecode(json) as List).map((e) {
        final m = Map<String, dynamic>.from(e as Map);
        if (m.containsKey('ownerScope')) m['ownerScope'] = scope;
        return m;
      }).toList();
      return jsonEncode(list);
    } catch (_) {
      return json;
    }
  }
}

abstract class MigrationStore {
  Future<TxMap> guestTransactions();
  Future<TxMap> memberTransactions();
  Future<void> writeMemberTransactions(TxMap docs);
  Future<Map<String, String>> guestSettings();
  Future<Map<String, String>> memberSettings();
  Future<void> writeMemberSettings(Map<String, String> values);
}

enum MigrationOutcome { success, nothingToMigrate, failed }

class MigrationReport {
  const MigrationReport({
    required this.outcome,
    this.copied = 0,
    this.alreadyPresent = 0,
    this.duplicates = 0,
    this.error,
  });
  final MigrationOutcome outcome;
  final int copied;
  final int alreadyPresent;
  final int duplicates;
  final String? error;
  bool get ok => outcome != MigrationOutcome.failed;
}

class GuestMigrationService {
  GuestMigrationService(this.store, {required this.memberScope});
  final MigrationStore store;
  final String memberScope;

  /// Copies guest data into the signed-in account, verifies it, and reports.
  /// The guest data is **never modified or deleted here**: if anything fails
  /// the guest keeps everything and the copy can be safely retried (writes
  /// are keyed by the original document id, so retries cannot duplicate).
  Future<MigrationReport> migrate() async {
    try {
      final guestTx = await store.guestTransactions();
      final memberTx = await store.memberTransactions();
      final plan = MigrationPlanner.plan(guestTx, memberTx);

      if (plan.toCopy.isNotEmpty) {
        await store.writeMemberTransactions(plan.toCopy);
      }

      final guestSettings = await store.guestSettings();
      final merged = MigrationPlanner.mergeSettings(
        guestSettings,
        await store.memberSettings(),
        memberScope: memberScope,
      );
      if (guestSettings.isNotEmpty) await store.writeMemberSettings(merged);

      // Verify before reporting success: every copied id must be readable.
      final after = await store.memberTransactions();
      final missing = plan.toCopy.keys.where((id) => !after.containsKey(id));
      if (missing.isNotEmpty) {
        return MigrationReport(
          outcome: MigrationOutcome.failed,
          error: 'verification-failed:${missing.length}',
        );
      }
      final verifiedSettings = await store.memberSettings();
      for (final key in guestSettings.keys) {
        if (!verifiedSettings.containsKey(key)) {
          return MigrationReport(
              outcome: MigrationOutcome.failed, error: 'settings-verify:$key');
        }
      }

      final nothing = guestTx.isEmpty && guestSettings.isEmpty;
      return MigrationReport(
        outcome: nothing
            ? MigrationOutcome.nothingToMigrate
            : MigrationOutcome.success,
        copied: plan.toCopy.length,
        alreadyPresent: plan.alreadyPresent.length,
        duplicates: plan.duplicates.length,
      );
    } catch (_) {
      // Deliberately no payload in the message: it may contain financial data.
      return const MigrationReport(
          outcome: MigrationOutcome.failed, error: 'exception');
    }
  }

  /// Real-world entry point used by the UI.
  static Future<MigrationReport> migrateActiveGuest() async {
    final uid = AccountService.user?.uid;
    if (uid == null || !GuestService.hasActiveGuest) {
      return const MigrationReport(
          outcome: MigrationOutcome.failed, error: 'no-session');
    }
    // Signed in with email now: join the guest workspace with this device's
    // recovery key so the rules let the account read what it moves.
    await GuestService.ensureGuestAccess();
    // The guest's settings on this phone are the newest: some may never
    // have reached the cloud. (Saving "the active workspace" here would
    // save the account's, now that it is signed in.)
    final local = await GuestService.localGuestSettings();
    return GuestMigrationService(
      FirestoreMigrationStore(
          guestId: GuestService.guestId, uid: uid, localGuest: local),
      memberScope: 'member:$uid',
    ).migrate();
  }
}

class FirestoreMigrationStore implements MigrationStore {
  FirestoreMigrationStore(
      {required this.guestId, required this.uid, this.localGuest = const {}});
  final String guestId;
  final String uid;

  /// The guest's settings as this phone holds them; they win over the
  /// cloud copy, which may be behind.
  final Map<String, String> localGuest;

  DocumentReference<Map<String, dynamic>> get _guest =>
      FirebaseFirestore.instance.collection('guests').doc(guestId);
  DocumentReference<Map<String, dynamic>> get _member =>
      FirebaseFirestore.instance.collection('users').doc(uid);

  Future<TxMap> _read(DocumentReference<Map<String, dynamic>> doc) async {
    final snap = await doc
        .collection('transactions')
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 20));
    return {for (final d in snap.docs) d.id: d.data()};
  }

  Future<Map<String, String>> _settings(
      DocumentReference<Map<String, dynamic>> doc) async {
    final snap = await doc
        .collection('settings')
        .doc('preferences')
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 15));
    final values = snap.data()?['values'];
    if (values is! Map) return {};
    return {
      for (final e in values.entries)
        if (e.value is String) '${e.key}': e.value as String,
    };
  }

  @override
  Future<TxMap> guestTransactions() => _read(_guest);
  @override
  Future<TxMap> memberTransactions() => _read(_member);
  @override
  Future<Map<String, String>> guestSettings() async =>
      {...await _settings(_guest), ...localGuest};
  @override
  Future<Map<String, String>> memberSettings() => _settings(_member);

  @override
  Future<void> writeMemberTransactions(TxMap docs) async {
    final entries = docs.entries.toList();
    for (var i = 0; i < entries.length; i += 400) {
      final batch = FirebaseFirestore.instance.batch();
      for (final e in entries.skip(i).take(400)) {
        batch.set(_member.collection('transactions').doc(e.key), e.value);
      }
      await batch.commit().timeout(const Duration(seconds: 20));
    }
  }

  @override
  Future<void> writeMemberSettings(Map<String, String> values) =>
      _member.collection('settings').doc('preferences').set({
        'values': values,
        'updatedAt': FieldValue.serverTimestamp()
      }).timeout(const Duration(seconds: 15));
}
