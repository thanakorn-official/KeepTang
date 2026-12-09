import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/screens/account_screen.dart';
import 'package:keeptang/widgets/pattern_background.dart';

void main() {
  testWidgets('start-up opens the sign-up form (confirm password) first',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: AccountScreen(embedded: true, startInRegister: true)));
    await tester.pump(const Duration(milliseconds: 300));
    // username + email + password + confirm password
    expect(find.byType(TextFormField), findsNWidgets(4));
  });

  testWidgets('by default the screen still opens on sign in', (tester) async {
    await tester
        .pumpWidget(const MaterialApp(home: AccountScreen(embedded: true)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(TextFormField), findsNWidgets(2));
  });

  testWidgets('the line patterns paint in light and dark without errors',
      (tester) async {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      for (final pattern in [BgPattern.grid, BgPattern.circuit]) {
        await tester.pumpWidget(MaterialApp(
          themeMode: mode,
          theme: ThemeData.light(),
          darkTheme: ThemeData.dark(),
          home: PatternBackground(
              pattern: pattern, child: const Scaffold(body: Text('x'))),
        ));
        await tester.pump();
        expect(tester.takeException(), isNull, reason: '$pattern $mode');
      }
    }
  });
}
