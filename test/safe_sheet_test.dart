import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/widgets/safe_sheet.dart';

void main() {
  // A 3-button navigation bar is about 48 logical pixels tall.
  const navBar = 48.0;

  Future<void> open(WidgetTester tester, {required bool safe}) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 2;
    tester.view.padding = const FakeViewPadding(bottom: navBar * 2);
    tester.view.viewPadding = const FakeViewPadding(bottom: navBar * 2);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () {
                Widget content(BuildContext _) => const Padding(
                      padding: EdgeInsets.all(16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('body'),
                          FilledButton(onPressed: null, child: Text('OK')),
                        ],
                      ),
                    );
                if (safe) {
                  showSafeSheet<void>(context: context, builder: content);
                } else {
                  showModalBottomSheet<void>(
                      context: context, builder: content);
                }
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('control: a plain sheet puts its button under the nav bar',
      (tester) async {
    await open(tester, safe: false);
    final bottom = tester.getBottomLeft(find.byType(FilledButton)).dy;
    // Proves the problem the helper solves: the plain sheet reaches into
    // the navigation bar area.
    expect(bottom, greaterThan(800.0 - navBar));
  });

  testWidgets('showSafeSheet keeps the button above the navigation bar',
      (tester) async {
    await open(tester, safe: true);
    final bottom = tester.getBottomLeft(find.byType(FilledButton)).dy;
    expect(bottom, lessThanOrEqualTo(800.0 - navBar));
  });
}
