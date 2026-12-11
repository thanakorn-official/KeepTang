import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/main.dart';
import 'package:keeptang/screens/slip_import_screen.dart';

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

    // Finding slips asks how far back in a card that pops up, not in a
    // card added further down the page.
    await tester.tap(find.text('Find every slip on this phone'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.byKey(const ValueKey('scan-range-week')), findsOneWidget);
    expect(find.byKey(const ValueKey('scan-range-start')), findsOneWidget);

    // Picking a period marks it; cancel closes the card and reads nothing.
    await tester.tap(find.byKey(const ValueKey('scan-range-today')));
    await tester.pump();
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('scan-range-today')),
            matching: find.byIcon(Icons.radio_button_checked_rounded)),
        findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Pick slip photos from the album'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
