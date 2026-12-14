import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/widgets/theme_transition.dart';

void main() {
  Future<void> show(WidgetTester tester, ValueNotifier<Brightness> mode,
      {bool still = false}) async {
    await tester.pumpWidget(ValueListenableBuilder<Brightness>(
      valueListenable: mode,
      builder: (_, brightness, __) => MaterialApp(
        theme: ThemeData(brightness: brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: still),
          child: ThemeTransition.wrap(child),
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => ThemeTransition.run(
                  context, () => mode.value = Brightness.dark),
              child: const Text('switch'),
            ),
          ),
        ),
      ),
    ));
  }

  // The overlay the transition puts over the app.
  final veil = find.byWidgetPredicate((w) =>
      w is CustomPaint && w.painter.runtimeType.toString() == '_RevealPainter');

  testWidgets('changes the theme under a veil that goes away', (tester) async {
    final mode = ValueNotifier(Brightness.light);
    await show(tester, mode);
    await tester.tap(find.text('switch'));
    await tester.pump();
    expect(mode.value, Brightness.dark);
    expect(veil, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 360));
    await tester.pumpAndSettle();
    expect(veil, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('with animations off it just changes', (tester) async {
    final mode = ValueNotifier(Brightness.light);
    await show(tester, mode, still: true);
    await tester.tap(find.text('switch'));
    await tester.pump();
    expect(mode.value, Brightness.dark);
    expect(veil, findsNothing);
  });
}
