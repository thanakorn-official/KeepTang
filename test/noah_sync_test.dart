import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/models/transaction_model.dart';
import 'package:keeptang/services/noah_sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

TransactionModel entry(String title,
        {bool hidden = false, String fill = '', String transfer = ''}) =>
    TransactionModel(
      id: title,
      title: title,
      amount: 50.5,
      date: DateTime(2026, 12, 2, 12, 30),
      isExpense: true,
      category: 'อาหาร',
      paymentMethod: 'Secret bank',
      referenceNumber: 'REF123',
      hiddenFromDashboard: hidden,
      balanceFillFor: fill,
      transferId: transfer,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final sent = <String>[];
  var noahIsOpen = true;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    sent.clear();
    noahIsOpen = true;
    NoahSyncService.useForTest((text) async {
      if (noahIsOpen) sent.add(text);
      return noahIsOpen;
    });
  });
  tearDown(() => NoahSyncService.useForTest(null));

  test('only what a summary needs is written', () {
    final text = NoahSyncService.payload([
      entry('ข้าว'),
      entry('hidden', hidden: true),
      entry('fill', fill: 'a'),
      entry('move', transfer: 't'),
    ], DateTime(2026, 12, 25));
    final file = jsonDecode(text) as Map<String, dynamic>;
    expect(file['app'], 'KeepTang');
    expect(file['format'], 1);
    expect(file['transactions'], [
      {
        'title': 'ข้าว',
        'amount': 50.5,
        'date': '2026-12-02T12:30:00.000',
        'isExpense': 1,
        'category': 'อาหาร',
      }
    ]);
    expect(text, isNot(contains('Secret bank')));
    expect(text, isNot(contains('REF123')));
  });

  testWidgets('with a linked account the entries go by themselves',
      (tester) async {
    await NoahSyncService.loadSettings();
    var linked = true;
    NoahSyncService.publishSoon([entry('a')], linked: () => linked);
    // The main page calls this while it is being built.
    expect(NoahSyncService.state.value, NoahSyncState.off);
    await tester.pump(const Duration(seconds: 4));
    expect(sent, hasLength(1));
    expect(NoahSyncService.state.value, NoahSyncState.sent);

    // Signing out: the page may still show the last list for a moment.
    await NoahSyncService.clear();
    NoahSyncService.publishSoon([entry('a')], linked: () => linked);
    linked = false;
    await tester.pump(const Duration(minutes: 5));
    expect(sent, hasLength(1));
    expect(NoahSyncService.state.value, NoahSyncState.off);
  });

  testWidgets('switched off stays off, also after a restart', (tester) async {
    await NoahSyncService.loadSettings();
    await NoahSyncService.setEnabled(false);
    NoahSyncService.publishSoon([entry('a')], linked: () => true);
    await tester.pump(const Duration(minutes: 5));
    await NoahSyncService.loadSettings();
    NoahSyncService.publishSoon([entry('b')], linked: () => true);
    await tester.pump(const Duration(minutes: 5));
    expect(sent, isEmpty);
  });

  testWidgets('without an account nothing goes before it is switched on',
      (tester) async {
    await NoahSyncService.loadSettings();
    NoahSyncService.publishSoon([entry('a')]);
    await tester.pump(const Duration(minutes: 5));
    expect(sent, isEmpty);
    await NoahSyncService.setEnabled(true);
    await tester.pump(const Duration(milliseconds: 1));
    expect(sent, hasLength(1));
    expect(NoahSyncService.state.value, NoahSyncState.sent);
  });

  testWidgets('changes go together, and the same list only once',
      (tester) async {
    await NoahSyncService.setEnabled(true);
    final last = [entry('a'), entry('b')];
    NoahSyncService.publishSoon([entry('a')]);
    await tester.pump(const Duration(seconds: 1));
    NoahSyncService.publishSoon(last);
    await tester.pump(const Duration(seconds: 4));
    expect(sent, hasLength(1));
    expect(sent.single, contains('"b"'));
    NoahSyncService.publishSoon(last);
    await tester.pump(const Duration(minutes: 5));
    expect(sent, hasLength(1));
  });

  testWidgets('it waits for NOAH to be opened', (tester) async {
    noahIsOpen = false;
    NoahSyncService.publishSoon([entry('a')]);
    await NoahSyncService.setEnabled(true);
    await tester.pump(const Duration(milliseconds: 1));
    expect(NoahSyncService.state.value, NoahSyncState.away);
    noahIsOpen = true;
    await tester.pump(const Duration(seconds: 61));
    expect(sent, hasLength(1));
    expect(NoahSyncService.state.value, NoahSyncState.sent);
  });

  testWidgets('the choice is kept, and signing out ends it', (tester) async {
    await NoahSyncService.setEnabled(true);
    NoahSyncService.useForTest((text) async {
      sent.add(text);
      return true;
    });
    await NoahSyncService.loadSettings();
    expect(NoahSyncService.enabled, isTrue);
    NoahSyncService.publishSoon([entry('a')]);
    await NoahSyncService.clear();
    await tester.pump(const Duration(minutes: 5));
    expect(sent, isEmpty);
    await NoahSyncService.loadSettings();
    expect(NoahSyncService.enabled, isFalse);
  });
}
