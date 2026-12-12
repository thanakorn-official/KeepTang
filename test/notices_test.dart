import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:keeptang/main.dart';
import 'package:keeptang/screens/release_history_screen.dart';
import 'package:keeptang/services/notice_service.dart';
import 'package:keeptang/services/release_notes.dart';
import 'package:keeptang/services/update_service.dart';
import 'package:keeptang/widgets/notice_bell.dart';
import 'package:shared_preferences/shared_preferences.dart';

AppRelease _release(String v, String notes, {DateTime? at}) => AppRelease(
      version: v,
      notes: notes,
      apkUrl: 'https://example.invalid/k.apk',
      pageUrl: '',
      publishedAt: at,
    );

void main() {
  setUpAll(() async {
    await initializeDateFormatting('th');
    await initializeDateFormatting('en');
  });

  setUp(() {
    languageNotifier.value = 'en';
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.resetStatic();
    SharedPreferences.setMockInitialValues({});
    NoticeService.reset();
  });

  group('release notes', () {
    const notes = '- chore: plugin registrants regenerated\n'
        '- feat(ux): tours go back as well as forward\n'
        '- fix(security): releases signed with a new key\n'
        '- fix: the tour scrolls to stops below the fold\n'
        '- test: more tests\n'
        '- Merged something without a prefix\n';

    test('prefixes become kinds; the text loses its prefix', () {
      final all = ReleaseNotes.parse(notes);
      expect(all.map((c) => c.kind), [
        ChangeKind.other,
        ChangeKind.feature,
        ChangeKind.security,
        ChangeKind.fix,
        ChangeKind.other,
        ChangeKind.other,
      ]);
      expect(all[1].text, 'Tours go back as well as forward');
    });

    test('people see security, then new, then fixes; chores are counted', () {
      final shown = ReleaseNotes.visible(notes);
      expect(shown.map((c) => c.kind), [
        ChangeKind.security,
        ChangeKind.feature,
        ChangeKind.fix,
      ]);
      expect(ReleaseNotes.internalCount(notes), 3);
      expect(ReleaseNotes.hasSecurity(notes), isTrue);
      expect(ReleaseNotes.hasSecurity('- feat: x'), isFalse);
    });
  });

  group('release list from GitHub', () {
    test('newest first, drafts and releases without an APK left out', () {
      Map<String, dynamic> r(String tag,
              {bool draft = false, bool apk = true}) =>
          {
            'tag_name': tag,
            'draft': draft,
            'body': '- fix: x',
            'published_at': '2026-12-12T06:56:39Z',
            'assets': [
              if (apk)
                {
                  'name': 'KeepTang-$tag.apk',
                  'browser_download_url': 'https://github.com/x/$tag.apk'
                }
            ],
          };
      final list = UpdateService.parseReleases([
        r('v1.5.8'),
        r('v1.5.10'),
        r('v1.6.0', draft: true),
        r('v1.5.9', apk: false),
      ]);
      expect(list.map((e) => e.version), ['1.5.10', '1.5.8']);
      expect(list.first.publishedAt, DateTime.utc(2026, 12, 12, 6, 56, 39));
      expect(UpdateService.parseReleases('not a list'), isEmpty);
    });
  });

  group('bell order and red dot', () {
    test('security update, waiting slips, new photos, then other updates', () {
      final plain = NoticeService.build(
          slipsWaiting: 2,
          newPhotos: 5,
          update: _release('1.6.0', '- feat: x'));
      expect(plain.map((n) => n.kind), [
        NoticeKind.slipsWaiting,
        NoticeKind.newPhotos,
        NoticeKind.update,
      ]);
      final secure = NoticeService.build(
          slipsWaiting: 2,
          newPhotos: 0,
          update: _release('1.6.0', '- fix(security): y'));
      expect(secure.map((n) => n.kind),
          [NoticeKind.securityUpdate, NoticeKind.slipsWaiting]);
    });

    test('nothing to say: empty, no dot', () async {
      await NoticeService.setSlips(waiting: 0, newPhotos: 0);
      expect(NoticeService.notices.value, isEmpty);
      expect(NoticeService.unread.value, isFalse);
    });

    test('a new notice lights the dot; seeing it clears it until it changes',
        () async {
      await NoticeService.setUpdate(_release('1.6.0', '- feat: x'));
      expect(NoticeService.unread.value, isTrue);
      await NoticeService.markAllSeen();
      expect(NoticeService.unread.value, isFalse);
      // Same thing again (e.g. the app came back to the front): no dot.
      await NoticeService.setUpdate(_release('1.6.0', '- feat: x'));
      expect(NoticeService.unread.value, isFalse);
      // A newer version, or one more slip: the dot is back.
      await NoticeService.setUpdate(_release('1.6.1', '- feat: x'));
      expect(NoticeService.unread.value, isTrue);
      await NoticeService.markAllSeen();
      await NoticeService.setSlips(waiting: 1, newPhotos: 0);
      expect(NoticeService.unread.value, isTrue);
    });
  });

  group('the bell', () {
    Future<void> pumpBell(WidgetTester tester,
        {Future<AppRelease?> Function()? update,
        int slips = 0,
        int photos = 0,
        void Function()? onInbox,
        void Function()? onPage}) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          appBar: AppBar(actions: [
            NoticeBell(
              slipsWaiting: () async => slips,
              onOpenSlipInbox: onInbox ?? () {},
              onOpenSlipPage: onPage ?? () {},
              checkUpdate: update ?? () async => null,
              countNewPhotos: () async => (photos, null),
            ),
          ]),
        ),
      ));
      await tester.pumpAndSettle();
    }

    Badge dot(WidgetTester tester) =>
        tester.widget<Badge>(find.byKey(const ValueKey('notice-dot')));

    testWidgets('red dot when there is something, gone once opened',
        (tester) async {
      await pumpBell(tester,
          slips: 3, update: () async => _release('9.0.0', '- feat: x'));
      expect(dot(tester).isLabelVisible, isTrue);
      await tester.tap(find.byKey(const ValueKey('notice-bell')));
      await tester.pumpAndSettle();
      expect(find.text('3 slips waiting to be saved'), findsOneWidget);
      expect(find.text('New version v9.0.0'), findsOneWidget);
      // Slips above the update, each with its own icon.
      final slipsY = tester
          .getTopLeft(find.byKey(const ValueKey('notice-slipsWaiting')))
          .dy;
      final updateY =
          tester.getTopLeft(find.byKey(const ValueKey('notice-update'))).dy;
      expect(slipsY, lessThan(updateY));
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('notice-update')),
              matching: find.byIcon(Icons.arrow_upward_rounded)),
          findsOneWidget);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('notice-slipsWaiting')),
              matching: find.byIcon(Icons.receipt_long_rounded)),
          findsOneWidget);
      expect(dot(tester).isLabelVisible, isFalse);
    });

    testWidgets('tapping a slip notice opens the right place', (tester) async {
      var inbox = 0, page = 0;
      await pumpBell(tester,
          slips: 1, photos: 4, onInbox: () => inbox++, onPage: () => page++);
      await tester.tap(find.byKey(const ValueKey('notice-bell')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('notice-newPhotos')));
      await tester.pumpAndSettle();
      expect(page, 1);
      await tester.tap(find.byKey(const ValueKey('notice-bell')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('notice-slipsWaiting')));
      await tester.pumpAndSettle();
      expect(inbox, 1);
    });

    testWidgets('nothing new: no dot, and the sheet says so', (tester) async {
      await pumpBell(tester);
      expect(dot(tester).isLabelVisible, isFalse);
      await tester.tap(find.byKey(const ValueKey('notice-bell')));
      await tester.pumpAndSettle();
      expect(find.text('No notifications'), findsOneWidget);
    });

    testWidgets('offline: no error, and it tries again later', (tester) async {
      var calls = 0;
      await pumpBell(tester, update: () async {
        calls++;
        if (calls == 1) throw Exception('offline');
        return _release('9.0.0', '- feat: x');
      });
      expect(dot(tester).isLabelVisible, isFalse);
      await tester.pump(const Duration(minutes: 2, seconds: 1));
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(dot(tester).isLabelVisible, isTrue);
      // Leave no timer running.
      await tester.pumpWidget(const SizedBox());
    });
  });

  group("About › What's new", () {
    final list = [
      _release('1.5.10', '- feat: a bell\n- fix(security): b\n- chore: c',
          at: DateTime.utc(2026, 12, 13)),
      _release('1.5.9', '- fix: d', at: DateTime.utc(2026, 12, 12)),
    ];

    testWidgets('lists versions, marks the installed one, opens details',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: ReleaseHistoryScreen(
          load: () async => list,
          cached: () async => const [],
          currentVersion: '1.5.9',
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('v1.5.10'), findsOneWidget);
      expect(find.text('Installed'), findsOneWidget);
      expect(find.text('New'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('release-1.5.10')));
      await tester.pumpAndSettle();
      expect(find.text('Security'), findsOneWidget);
      expect(find.text('A bell'), findsOneWidget);
      expect(find.text('B'), findsOneWidget);
      expect(find.text('and 1 changes under the hood'), findsOneWidget);
    });

    testWidgets('offline with nothing saved: says so, with a retry',
        (tester) async {
      var tries = 0;
      await tester.pumpWidget(MaterialApp(
        home: ReleaseHistoryScreen(
          load: () async {
            tries++;
            throw Exception('offline');
          },
          cached: () async => const [],
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Could not load'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(tries, 2);
    });

    testWidgets('offline with a saved list: shows it', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: ReleaseHistoryScreen(
          load: () async => throw Exception('offline'),
          cached: () async => list,
          currentVersion: '1.5.9',
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('v1.5.9'), findsOneWidget);
      expect(find.text('Offline: showing the list from last time'),
          findsOneWidget);
    });
  });
}
