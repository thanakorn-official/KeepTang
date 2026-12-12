import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/utils/dispose_later.dart';

/// Opens a dialog with a text field the way the app's confirm dialogs do,
/// closes it with Back (no result) and hands the controller to [release].
Future<void> _openAndBack(
    WidgetTester tester, void Function(TextEditingController) release) async {
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => TextButton(
        onPressed: () async {
          final controller = TextEditingController();
          await showDialog<String>(
            context: context,
            builder: (_) => AlertDialog(
              content: TextFormField(controller: controller, autofocus: true),
            ),
          );
          release(controller);
        },
        child: const Text('open'),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextFormField), 'G-abc');
  // Back (or Esc) closes the dialog while it can still animate away.
  final navigator = tester.state<NavigatorState>(find.byType(Navigator));
  navigator.maybePop();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('disposeAfterClose waits until the dialog is gone',
      (tester) async {
    late TextEditingController used;
    await _openAndBack(tester, (c) {
      used = c;
      disposeAfterClose([c]);
    });
    expect(tester.takeException(), isNull);
    await tester.pump(disposeDelay);
    // Disposed by now: adding a listener asserts.
    expect(() => used.addListener(() {}), throwsFlutterError);
  });

  test('no dialog in lib disposes its controllers straight away', () {
    // Each of these files once called controller.dispose() right after
    // `await showDialog`, which threw when the dialog was closed with Back.
    for (final path in [
      'lib/screens/account_management_screen.dart',
      'lib/onboarding/steps/categories_step.dart',
    ]) {
      final src = File(path).readAsStringSync();
      expect(
          src.contains(
              RegExp(r'^\s+\w*[cC]ontroller\.dispose\(\);', multiLine: true)),
          isFalse,
          reason: path);
    }
  });
}
