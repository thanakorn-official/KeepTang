import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/services/guest_migration_service.dart';

class FakeStore implements MigrationStore {
  FakeStore({
    required this.guestTx,
    this.memberTx = const {},
    this.guestSet = const {},
    this.memberSet = const {},
    this.failWrite = false,
    this.dropWrites = false,
  });
  TxMap guestTx;
  TxMap memberTx;
  Map<String, String> guestSet;
  Map<String, String> memberSet;
  bool failWrite;
  bool dropWrites; // simulates silent write loss -> verification must fail
  int guestMutations = 0;

  @override
  Future<TxMap> guestTransactions() async => guestTx;
  @override
  Future<TxMap> memberTransactions() async => memberTx;
  @override
  Future<Map<String, String>> guestSettings() async => guestSet;
  @override
  Future<Map<String, String>> memberSettings() async => memberSet;
  @override
  Future<void> writeMemberTransactions(TxMap docs) async {
    if (failWrite) throw Exception('network');
    if (dropWrites) return;
    memberTx = {...memberTx, ...docs};
  }

  @override
  Future<void> writeMemberSettings(Map<String, String> values) async {
    if (failWrite) throw Exception('network');
    memberSet = {...values};
  }
}

Map<String, dynamic> tx(String title, num amount,
        {String date = '2026-06-10T10:00:00', String? ref, int expense = 1}) =>
    {
      'title': title,
      'amount': amount,
      'date': date,
      'isExpense': expense,
      'category': 'อาหาร',
      'paymentMethod': 'เงินสด',
      if (ref != null) 'referenceNumber': ref,
    };

void main() {
  test('copies transactions, categories, accounts and ledger', () async {
    final accounts = jsonEncode([
      {'id': 'a1', 'ownerScope': 'guest:g', 'name': 'K'}
    ]);
    final store = FakeStore(
      guestTx: {
        't1': tx('a', 10),
        't2': tx('b', 20, date: '2026-06-11T10:00:00')
      },
      guestSet: {
        'app_categories_list': jsonEncode(['อาหาร']),
        'app_payment_accounts_v2': accounts,
      },
    );
    final report =
        await GuestMigrationService(store, memberScope: 'member:u').migrate();
    expect(report.outcome, MigrationOutcome.success);
    expect(report.copied, 2);
    expect(store.memberTx.keys, containsAll(['t1', 't2']));
    expect(
        jsonDecode(store.memberSet['app_payment_accounts_v2']!)[0]
            ['ownerScope'],
        'member:u');
    // Guest data is untouched.
    expect(store.guestTx.length, 2);
    expect(store.guestSet.length, 2);
  });

  test('is idempotent: running twice never duplicates', () async {
    final store = FakeStore(guestTx: {'t1': tx('a', 10)});
    final svc = GuestMigrationService(store, memberScope: 'member:u');
    await svc.migrate();
    final second = await svc.migrate();
    expect(second.copied, 0);
    expect(second.alreadyPresent, 1);
    expect(store.memberTx.length, 1);
  });

  test('skips equivalent records already in the account (different id)',
      () async {
    final store = FakeStore(
      guestTx: {'g1': tx('a', 10, ref: 'REF123456')},
      memberTx: {'m1': tx('a', 10, ref: 'ref-123456')},
    );
    final r =
        await GuestMigrationService(store, memberScope: 'member:u').migrate();
    expect(r.duplicates, 1);
    expect(store.memberTx.keys, ['m1']);
  });

  test('two genuinely different same-amount rows are both kept', () async {
    final store = FakeStore(guestTx: {
      'a': tx('coffee', 50, date: '2026-06-10T08:00:00'),
      'b': tx('coffee', 50, date: '2026-06-10T15:00:00'),
    });
    final r = await GuestMigrationService(store, memberScope: 'm').migrate();
    expect(r.copied, 2);
  });

  test('two guest entries that look alike are both moved', () async {
    // Typed by hand at the same minute: same amount, title and account.
    final store = FakeStore(guestTx: {
      'a': tx('coffee', 50),
      'b': tx('coffee', 50),
      'c': tx('coffee', 50),
    });
    final r = await GuestMigrationService(store, memberScope: 'm').migrate();
    expect(r.copied, 3);
    expect(r.duplicates, 0);
    expect(store.memberTx.keys, containsAll(['a', 'b', 'c']));
  });

  test('a guest entry the account already holds is still skipped once',
      () async {
    final store = FakeStore(
      guestTx: {'a': tx('coffee', 50), 'b': tx('tea', 40)},
      memberTx: {'m': tx('coffee', 50)},
    );
    final r = await GuestMigrationService(store, memberScope: 'm').migrate();
    expect(r.duplicates, 1);
    expect(r.copied, 1);
  });

  test('running the move again brings back look-alikes left behind', () async {
    // An earlier version moved only the first of three look-alike entries.
    final store = FakeStore(
      guestTx: {
        'a': tx('coffee', 50),
        'b': tx('coffee', 50),
        'c': tx('coffee', 50)
      },
      memberTx: {'a': tx('coffee', 50)},
    );
    final r = await GuestMigrationService(store, memberScope: 'm').migrate();
    expect(r.alreadyPresent, 1);
    expect(r.copied, 2);
    expect(store.memberTx.keys, containsAll(['a', 'b', 'c']));
  });

  test('both halves of a transfer move (they share the slip reference)',
      () async {
    final out = tx('transfer out', 100, ref: '149890895')
      ..['paymentMethod'] = 'Krungthai'
      ..['transferId'] = 't1';
    final into = tx('transfer in', 100, ref: '149890895', expense: 0)
      ..['paymentMethod'] = 'PaoTang'
      ..['transferId'] = 't1';
    final store = FakeStore(guestTx: {'out': out, 'in': into});
    final r = await GuestMigrationService(store, memberScope: 'm').migrate();
    expect(r.copied, 2);
    expect(store.memberTx.keys, containsAll(['out', 'in']));
  });

  test('failure reports failed and leaves guest data intact', () async {
    final store = FakeStore(guestTx: {'t1': tx('a', 10)}, failWrite: true);
    final r = await GuestMigrationService(store, memberScope: 'm').migrate();
    expect(r.outcome, MigrationOutcome.failed);
    expect(store.guestTx.length, 1);
    expect(r.error, 'exception'); // no financial data in the message
  });

  test('verification failure is reported, not treated as success', () async {
    final store = FakeStore(guestTx: {'t1': tx('a', 10)}, dropWrites: true);
    final r = await GuestMigrationService(store, memberScope: 'm').migrate();
    expect(r.outcome, MigrationOutcome.failed);
    expect(r.error, startsWith('verification-failed'));
  });

  test('empty guest reports nothingToMigrate', () async {
    final r =
        await GuestMigrationService(FakeStore(guestTx: {}), memberScope: 'm')
            .migrate();
    expect(r.outcome, MigrationOutcome.nothingToMigrate);
  });

  test('settings merge keeps account values and unions lists', () {
    final merged = MigrationPlanner.mergeSettings(
      {
        'app_categories_list': jsonEncode(['a', 'b']),
        'app_category_color_values': jsonEncode({'a': 1, 'b': 2}),
      },
      {
        'app_categories_list': jsonEncode(['b', 'c']),
        'app_category_color_values': jsonEncode({'b': 99}),
      },
      memberScope: 'member:u',
    );
    expect(jsonDecode(merged['app_categories_list']!), ['b', 'c', 'a']);
    expect(jsonDecode(merged['app_category_color_values']!), {'a': 1, 'b': 99});
  });
}
