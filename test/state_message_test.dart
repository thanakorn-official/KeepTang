import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/widgets/state_message.dart';

void main() {
  testWidgets('says what happened and offers the one thing to do',
      (tester) async {
    var tapped = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StateMessage(
          kind: StateKind.error,
          title: 'Could not load',
          message: 'Check the internet',
          actionLabel: 'Try again',
          onAction: () => tapped++,
        ),
      ),
    ));
    expect(find.text('Could not load'), findsOneWidget);
    expect(find.text('Check the internet'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_off_rounded), findsOneWidget);
    await tester.tap(find.text('Try again'));
    expect(tapped, 1);
  });

  testWidgets('an empty state has no button unless one is given',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
          body: StateMessage(kind: StateKind.empty, title: 'Nothing yet')),
    ));
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byIcon(Icons.inbox_rounded), findsOneWidget);
  });

  testWidgets('fits a small phone with the largest text', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(
            size: Size(320, 480), textScaler: TextScaler.linear(2)),
        child: Scaffold(
          body: SingleChildScrollView(
            child: StateMessage(
              kind: StateKind.empty,
              title: 'No transactions yet in this account',
              message: 'Tap + below to add your first entry',
              actionLabel: 'Add',
              onAction: () {},
            ),
          ),
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
  });
}
