import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/main.dart';
import 'package:keeptang/onboarding/onboarding_widgets.dart';
import 'package:keeptang/screens/slip_import_screen.dart';
import 'package:keeptang/widgets/info_button.dart';

void main() {
  setUp(() => languageNotifier.value = 'en');

  testWidgets('a step shows its title, and its explanation only behind "i"',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: StepScaffold(
        title: 'Accounts',
        subtitle: 'Add each account with what is in it now',
        stepNumber: 3,
        stepCount: 6,
        child: SizedBox(),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Accounts'), findsOneWidget);
    expect(find.text('Add each account with what is in it now'), findsNothing);
    expect(find.byType(StepProgress), findsOneWidget);

    await tester.tap(find.byType(InfoButton));
    await tester.pumpAndSettle();
    expect(
        find.text('Add each account with what is in it now'), findsOneWidget);
  });

  testWidgets('a step with nothing to explain has no "i"', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: StepScaffold(title: 'Theme', child: SizedBox()),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(InfoButton), findsNothing);
  });

  testWidgets('a choice card keeps its description behind "i"', (tester) async {
    var picked = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ChoiceCard(
          icon: Icons.person_outline_rounded,
          title: 'Guest',
          description: 'Start now without signing up',
          selected: false,
          onTap: () => picked++,
        ),
      ),
    ));
    expect(find.text('Start now without signing up'), findsNothing);
    await tester.tap(find.text('Guest'));
    expect(picked, 1);
    await tester.tap(find.byType(InfoButton));
    await tester.pumpAndSettle();
    expect(find.text('Start now without signing up'), findsOneWidget);
    expect(picked, 1, reason: 'the "i" does not pick the card');
  });

  testWidgets('the setup slip page shows where the user is in setup',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(
      home: SlipImportScreen(
        staged: StagedSetup(accounts: [], categories: [], kinds: {}),
        stepNumber: 4,
        stepCount: 6,
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(StepProgress), findsOneWidget);
    expect(find.text('4/6'), findsOneWidget);
    // The numbered steps say it; no extra line of text during setup.
    expect(find.text('Add slips, check them, then save'), findsNothing);
  });
}
