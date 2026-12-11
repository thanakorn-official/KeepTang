import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/main.dart';
import 'package:keeptang/widgets/coach_tour.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final a = GlobalKey(), b = GlobalKey(), c = GlobalKey();

  Future<void> pumpPage(WidgetTester tester,
      {bool reduceMotion = false, String id = 'test'}) async {
    languageNotifier.value = 'en';
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
          data:
              MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
          child: child!),
      home: Builder(
        builder: (context) => Scaffold(
          body: Column(children: [
            SizedBox(key: a, height: 60, child: const Text('menu')),
            SizedBox(key: b, height: 60, child: const Text('add')),
            SizedBox(key: c, height: 60, child: const Text('settings')),
            TextButton(
              onPressed: () => CoachTour.maybeShow(context, id: id, steps: [
                CoachStep(target: a, title: 'Menu', text: 'm'),
                CoachStep(target: b, title: 'Add', text: 'a'),
                CoachStep(target: c, title: 'Settings', text: 's'),
              ]),
              child: const Text('tour'),
            ),
          ]),
        ),
      ),
    ));
  }

  Future<void> start(WidgetTester tester) async {
    await tester.tap(find.text('tour'));
    await tester.pumpAndSettle();
  }

  setUp(() {
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.resetStatic();
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('next and back move between stops, with 1/3 shown',
      (tester) async {
    await pumpPage(tester);
    await start(tester);
    expect(find.text('Menu'), findsOneWidget);
    expect(find.text('1/3'), findsOneWidget);
    expect(find.byKey(const ValueKey('tour-back')), findsNothing);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Add'), findsOneWidget);
    expect(find.text('2/3'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tour-back')));
    await tester.pumpAndSettle();
    expect(find.text('Menu'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tour-close')));
    await tester.pumpAndSettle();
  });

  testWidgets('it can be left on any stop, and is not shown again',
      (tester) async {
    await pumpPage(tester);
    await start(tester);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tour-close')));
    await tester.pumpAndSettle();
    expect(find.text('Add'), findsNothing);

    await start(tester);
    expect(find.text('Menu'), findsNothing, reason: 'seen once is enough');

    await CoachTour.resetAll();
    await start(tester);
    expect(find.text('Menu'), findsOneWidget,
        reason: 'Settings brings it back');
  });

  testWidgets('keyboard: arrows move, Escape leaves', (tester) async {
    await pumpPage(tester, id: 'keys');
    await start(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('Add'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(find.text('Menu'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Menu'), findsNothing);
  });

  testWidgets('the last stop says Done and closes', (tester) async {
    await pumpPage(tester, id: 'done');
    await start(tester);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Got it'), findsOneWidget);
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsNothing);
  });

  testWidgets('with "reduce motion" it opens without animating',
      (tester) async {
    await pumpPage(tester, reduceMotion: true, id: 'calm');
    await tester.tap(find.text('tour'));
    await tester.pump();
    await tester.pump();
    final fade = find.ancestor(
        of: find.text('Menu'), matching: find.byType(FadeTransition));
    expect(fade, findsNothing);
    await tester.tap(find.byKey(const ValueKey('tour-close')));
    await tester.pumpAndSettle();
  });

  testWidgets('a tour seen before tours were kept per user stays seen',
      (tester) async {
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.resetStatic();
    SharedPreferences.setMockInitialValues({'coach_tour_done_test': true});
    await pumpPage(tester);
    await start(tester);
    expect(find.text('Menu'), findsNothing);
  });

  testWidgets('a page replaced while its tour is open does not block others',
      (tester) async {
    await pumpPage(tester, id: 'first');
    await start(tester);
    expect(find.text('Menu'), findsOneWidget);
    // The whole page goes away with its tour still open.
    await tester.pumpWidget(const SizedBox());
    await pumpPage(tester, id: 'second');
    await start(tester);
    expect(find.text('Menu'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tour-close')));
    await tester.pumpAndSettle();
  });

  testWidgets('with scroll on, a stop below the fold is scrolled to',
      (tester) async {
    tester.view.physicalSize = const Size(400, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final top = GlobalKey(), low = GlobalKey();
    languageNotifier.value = 'en';
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: ListView(children: [
            TextButton(
              onPressed: () => CoachTour.maybeShow(context,
                  id: 'scroll',
                  scroll: true,
                  steps: [
                    CoachStep(target: top, title: 'Top', text: 't'),
                    CoachStep(target: low, title: 'Low', text: 'l'),
                  ]),
              child: const Text('tour'),
            ),
            SizedBox(key: top, height: 60, child: const Text('top')),
            const SizedBox(height: 620),
            SizedBox(key: low, height: 60, child: const Text('low')),
          ]),
        ),
      ),
    ));
    await start(tester);
    expect(find.text('1/2'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Low'), findsOneWidget);
    final r = tester.getRect(find.text('low'));
    expect(r.top >= 0 && r.bottom <= 600, isTrue);
    await tester.tap(find.byKey(const ValueKey('tour-close')));
    await tester.pumpAndSettle();
  });
}
