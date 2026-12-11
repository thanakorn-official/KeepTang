import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/main.dart';
import 'package:keeptang/screens/privacy_screen.dart';
import 'package:keeptang/services/data_export_service.dart';
import 'package:keeptang/services/guest_service.dart';
import 'package:keeptang/utils/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => languageNotifier.value = 'en');

  Map<String, dynamic> tx(String id,
          {String title = 'Lunch',
          num amount = 70,
          String date = '2026-12-10T12:30:00.000',
          bool expense = true,
          Object? deletedAt}) =>
      {
        'id': id,
        'title': title,
        'amount': amount,
        'date': date,
        'isExpense': expense,
        'category': 'Food',
        'paymentMethod': 'KBank',
        'referenceNumber': 'REF1',
        if (deletedAt != null) 'deletedAt': deletedAt,
      };

  group('CSV', () {
    test('starts with a BOM so Excel reads Thai, and has a header row', () {
      final csv = DataExport.toCsv([tx('a', title: 'ข้าวมันไก่')]);
      expect(csv.startsWith('﻿'), isTrue);
      final lines = csv.substring(1).trimRight().split('\r\n');
      expect(lines, hasLength(2));
      expect(lines[0], startsWith('Date,Type,Name,Amount'));
      expect(lines[1],
          '2026-12-10 12:30,Expense,ข้าวมันไก่,70.00,Food,KBank,REF1,,,,a');
    });

    test('commas, quotes and new lines stay inside their cell', () {
      final csv = DataExport.toCsv([tx('a', title: 'Tea, "big"\nwith ice')]);
      expect(csv, contains('"Tea, ""big""\nwith ice"'));
    });

    test('text that a spreadsheet would run as a formula is defused', () {
      for (final bad in ['=HYPERLINK("x")', '+1+1', '-2+3', '@SUM(A1)']) {
        final csv = DataExport.toCsv([tx('a', title: bad)]);
        final row = csv.trimRight().split('\r\n')[1];
        // The Name cell (quoted or not) starts with an apostrophe.
        expect(RegExp("^[^,]+,[^,]+,\"?'").hasMatch(row), isTrue, reason: row);
      }
      // Amounts are numbers, never touched.
      expect(DataExport.safeText('70.00'), '70.00');
    });

    test('income, trash and the newest-first order are shown', () {
      final rows = DataExport.sortRows([
        tx('old', date: '2026-01-01T00:00:00.000'),
        tx('new',
            date: '2026-12-01T00:00:00.000',
            expense: false,
            deletedAt: Timestamp.fromDate(DateTime(2026, 12, 2))),
      ]);
      expect(rows.first['id'], 'new');
      final line = DataExport.toCsv(rows).split('\r\n')[1];
      expect(line, contains('Income'));
      expect(line, contains(',yes,'));
    });
  });

  group('JSON', () {
    test('keeps every field, turns timestamps into text, adds settings', () {
      final text = DataExport.toJson(
        rows: [
          tx('a', deletedAt: Timestamp.fromDate(DateTime.utc(2026, 12, 2)))
        ],
        settings: {
          'app_categories_list': ['Food']
        },
        exportedAt: DateTime.utc(2026, 12, 11),
        account: false,
      );
      final json = jsonDecode(text) as Map<String, dynamic>;
      expect(json['app'], 'KeepTang');
      expect(json['workspace'], 'guest');
      expect(json['transactionCount'], 1);
      final row = (json['transactions'] as List).single as Map;
      expect(row['referenceNumber'], 'REF1');
      expect(row['deletedAt'], startsWith('2026-12-02'));
      expect(json['settings']['app_categories_list'], ['Food']);
    });

    test('the file names carry the date and the right extension', () {
      final at = DateTime(2026, 12, 11, 9, 5);
      expect(DataExport.fileName(ExportFormat.csv, at),
          'keeptang-2026-12-11-0905.csv');
      expect(DataExport.mime(ExportFormat.json), 'application/json');
    });
  });

  test('the settings in the file never include the Guest ID or its key',
      () async {
    SharedPreferences.setMockInitialValues({
      'guest_id': 'G-secret',
      'guest_access_key': 'f' * 32,
      'guest_username': 'Someone',
      'app_categories_list': '["Food","Travel"]',
      'app_payments_list': 'not json',
    });
    final settings = await GuestService.exportableSettings();
    expect(settings['app_categories_list'], ['Food', 'Travel']);
    expect(settings['app_payments_list'], 'not json');
    final all = jsonEncode(settings);
    expect(all, isNot(contains('G-secret')));
    expect(all, isNot(contains('f' * 32)));
    expect(all, isNot(contains('Someone')));
  });

  group('saving goes through Android\'s "save as"', () {
    const channel = MethodChannel('keeptang/export');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    Future<ExportResult> saveWith(Object? Function(MethodCall) reply) {
      messenger.setMockMethodCallHandler(channel, (call) async => reply(call));
      return DataExport.save(
          'k.csv', 'text/csv', Uint8List.fromList(utf8.encode('x')));
    }

    test('saved, backed out, or failed', () async {
      MethodCall? seen;
      expect(
          await saveWith((c) {
            seen = c;
            return true;
          }),
          ExportResult.saved);
      expect(seen!.method, 'save');
      expect((seen!.arguments as Map)['name'], 'k.csv');
      expect(await saveWith((_) => false), ExportResult.cancelled);
      expect(await saveWith((_) => throw PlatformException(code: 'write')),
          ExportResult.failed);
    });
  });

  group('privacy page', () {
    testWidgets('shows every section and the download button', (tester) async {
      var opened = 0;
      await tester.pumpWidget(
          MaterialApp(home: PrivacyScreen(onExport: () => opened++)));
      await tester.pumpAndSettle();
      for (final (_, title, _) in PrivacyScreen.sections) {
        await tester.scrollUntilVisible(find.text(T.get(title)), 200);
        expect(find.text(T.get(title)), findsOneWidget);
      }
      await tester.scrollUntilVisible(
          find.byKey(const ValueKey('privacy-export')), 200);
      await tester.tap(find.byKey(const ValueKey('privacy-export')));
      expect(opened, 1);
    });

    test('every privacy text exists in Thai and English', () {
      for (final lang in ['th', 'en']) {
        languageNotifier.value = lang;
        for (final (_, title, text) in PrivacyScreen.sections) {
          expect(T.get(title), isNot(title), reason: '$lang $title');
          expect(T.get(text), isNot(text), reason: '$lang $text');
        }
      }
    });

    // The page must describe what the app really does. If one of these
    // fails, the app changed: update the privacy text with it.
    test('its claims still match the app', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      for (final tracker in [
        'firebase_analytics',
        'firebase_crashlytics',
        'firebase_storage',
        'google_mobile_ads',
      ]) {
        expect(pubspec, isNot(contains(tracker)),
            reason: 'privacy page says: no tracking, slips not uploaded');
      }
      final settings =
          File('lib/screens/settings_screen.dart').readAsStringSync();
      expect(settings, contains('Duration(days: 30)'),
          reason: 'privacy page says: trash kept 30 days');
      final store =
          File('lib/services/slips/slip_image_store.dart').readAsStringSync();
      expect(store, contains('getApplicationSupportDirectory'),
          reason: 'privacy page says: slip pictures stay on the phone');
    });
  });
}
