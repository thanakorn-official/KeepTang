import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/main.dart';
import 'package:keeptang/onboarding/slip_import_screen.dart';

void main() {
  testWidgets('the slip page opens on three big, labelled steps',
      (tester) async {
    final language = languageNotifier.value;
    languageNotifier.value = 'en';
    addTearDown(() => languageNotifier.value = language);
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const MaterialApp(
      home: SlipImportScreen(
        staged: StagedSetup(accounts: [], categories: [], kinds: {}),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Pick slips'), findsOneWidget);
    expect(find.text('Check'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    expect(find.text('Pick slip photos from the album'), findsOneWidget);
    expect(find.text('Take a photo of a slip'), findsOneWidget);
    expect(find.text('Find every slip on this phone'), findsOneWidget);

    // The scan options open in place.
    await tester.tap(find.text('Find every slip on this phone'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(ChoiceChip), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
