import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/utils/app_theme.dart';
import 'package:keeptang/widgets/kind_tabs.dart';
import 'package:keeptang/widgets/slip_permission_panel.dart';

void main() {
  Future<List<TxKind>> pumpKinds(WidgetTester tester) async {
    final seen = <TxKind>[];
    var kind = TxKind.expense;
    await tester.pumpWidget(MaterialApp(
      theme: AppThemes.lightTheme(),
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => KindSwipe(
            kind: kind,
            onChanged: (k) => setState(() {
              kind = k;
              seen.add(k);
            }),
            child: Column(children: [
              KindTabs(
                  kind: kind,
                  onChanged: (k) => setState(() {
                        kind = k;
                        seen.add(k);
                      })),
              Container(
                  key: const ValueKey('body'),
                  height: 300,
                  color: Colors.transparent),
            ]),
          ),
        ),
      ),
    ));
    return seen;
  }

  testWidgets('swiping left goes expense → income → transfer and stops',
      (tester) async {
    final seen = await pumpKinds(tester);
    for (var i = 0; i < 3; i++) {
      await tester.fling(
          find.byKey(const ValueKey('body')), const Offset(-300, 0), 1500);
      await tester.pumpAndSettle();
    }
    expect(seen, [TxKind.income, TxKind.transfer]);
  });

  testWidgets('swiping right goes back, and a tap picks a kind',
      (tester) async {
    final seen = await pumpKinds(tester);
    await tester.tap(find.byKey(const ValueKey('kind-transfer')));
    await tester.pumpAndSettle();
    await tester.fling(
        find.byKey(const ValueKey('body')), const Offset(300, 0), 1500);
    await tester.pumpAndSettle();
    expect(seen, [TxKind.transfer, TxKind.income]);
  });

  testWidgets('a slow drag does not change the kind', (tester) async {
    final seen = await pumpKinds(tester);
    await tester.drag(find.byKey(const ValueKey('body')), const Offset(-40, 0));
    await tester.pumpAndSettle();
    expect(seen, isEmpty);
  });

  Future<List<TxKind>> pumpWith(WidgetTester tester, Widget body) async {
    final seen = <TxKind>[];
    var kind = TxKind.expense;
    await tester.pumpWidget(MaterialApp(
      theme: AppThemes.lightTheme(),
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => KindSwipe(
            kind: kind,
            onChanged: (k) => setState(() {
              kind = k;
              seen.add(k);
            }),
            child: body,
          ),
        ),
      ),
    ));
    return seen;
  }

  testWidgets('a swipe that starts on a text field still changes the kind',
      (tester) async {
    final seen = await pumpWith(
        tester,
        const Column(children: [
          TextField(key: ValueKey('field')),
          SizedBox(height: 300),
        ]));
    await tester.drag(
        find.byKey(const ValueKey('field')), const Offset(-200, 0));
    await tester.pumpAndSettle();
    expect(seen, [TxKind.income]);
  });

  testWidgets('scrolling a sideways list does not change the kind',
      (tester) async {
    final seen = await pumpWith(
        tester,
        SizedBox(
          height: 80,
          child: ListView(
            key: const ValueKey('chips'),
            scrollDirection: Axis.horizontal,
            children: [
              for (var i = 0; i < 30; i++)
                const SizedBox(width: 80, child: Text('chip')),
            ],
          ),
        ));
    await tester.drag(
        find.byKey(const ValueKey('chips')), const Offset(-200, 0));
    await tester.pumpAndSettle();
    expect(seen, isEmpty);
  });

  testWidgets('scrolling up and down does not change the kind', (tester) async {
    final seen = await pumpWith(tester, const SizedBox(height: 600));
    await tester.dragFrom(const Offset(200, 300), const Offset(-60, 220));
    await tester.pumpAndSettle();
    expect(seen, isEmpty);
  });

  testWidgets('the auto-scan card holds the switch and the access button',
      (tester) async {
    bool? switched;
    var asked = 0;
    await tester.pumpWidget(MaterialApp(
      theme: AppThemes.lightTheme(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: AutoScanCard(
            on: false,
            onChanged: (v) => switched = v,
            access: null,
            busy: false,
            onAsk: () => asked++,
          ),
        ),
      ),
    ));
    final sw = find.byKey(const ValueKey('auto-scan-switch'));
    final ask = find.byKey(const ValueKey('auto-scan-ask'));
    expect(sw, findsOneWidget);
    expect(ask, findsOneWidget);
    await tester.tap(sw);
    await tester.tap(ask);
    expect(switched, isTrue);
    expect(asked, 1);
  });

  testWidgets('the top-right button opens the card instead of switching',
      (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      theme: AppThemes.lightTheme(),
      home: Scaffold(
        appBar: AppBar(actions: [
          AutoScanButton(on: false, open: false, onTap: () => taps++),
        ]),
      ),
    ));
    await tester.tap(find.byType(AutoScanButton));
    expect(taps, 1);
  });
}
