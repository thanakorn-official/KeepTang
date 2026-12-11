import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/widgets/glow_badge.dart';

/// "Reduce motion" (Android: remove animations) is honoured.
void main() {
  Future<void> pump(WidgetTester tester, bool reduce) =>
      tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduce),
          child: const RiseIn(child: Text('hello')),
        ),
      ));

  testWidgets('content rises in normally', (tester) async {
    await pump(tester, false);
    expect(find.byType(TweenAnimationBuilder<double>), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('with reduce motion it is simply there', (tester) async {
    await pump(tester, true);
    expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
    expect(find.text('hello'), findsOneWidget);
  });
}
