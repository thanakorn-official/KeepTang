import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/screens/account_screen.dart';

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
}
