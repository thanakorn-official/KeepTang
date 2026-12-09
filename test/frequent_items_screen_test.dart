import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/screens/smart_memory_screen.dart';
import 'package:keeptang/services/guest_service.dart';
import 'package:keeptang/services/smart_memory_service.dart';
import 'package:keeptang/utils/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> open(WidgetTester tester, SmartMemory memory) async {
    SharedPreferences.setMockInitialValues({
      GuestService.workspacePreferenceKey(SmartMemoryStore.key):
          memory.encode(),
    });
    await tester.pumpWidget(const MaterialApp(home: SmartMemoryScreen()));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
  }

  void learn(SmartMemory m, String title, int times) {
    for (var i = 0; i < times; i++) {
      m.learn(
          title: title,
          amountSatang: 6500,
          isExpense: true,
          at: DateTime(2026, 3, 2 + i),
          category: 'อาหาร',
          payment: 'cash');
    }
  }

  testWidgets('lists only items used 5 times or more, most used first',
      (tester) async {
    final m = SmartMemory();
    learn(m, 'Coffee', 6);
    learn(m, 'Noodles', 9);
    learn(m, 'Tea', 4);
    learn(m, 'Taxi', 1);
    await open(tester, m);

    expect(find.text('Coffee'), findsOneWidget);
    expect(find.text('Noodles'), findsOneWidget);
    expect(find.text('Tea'), findsNothing);
    expect(find.text('Taxi'), findsNothing);
    // Most used first.
    expect(tester.getTopLeft(find.text('Noodles')).dy,
        lessThan(tester.getTopLeft(find.text('Coffee')).dy));
    expect(find.textContaining(T.get('frequentHidden').split('{n}').first),
        findsOneWidget);
  });

  testWidgets('a starred item stays even below 5 uses', (tester) async {
    final m = SmartMemory();
    learn(m, 'Coffee', 6);
    learn(m, 'Latte', 2);
    m.toggleFavorite('Latte');
    await open(tester, m);
    expect(find.text('Latte'), findsOneWidget);
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);
  });

  testWidgets('empty state explains the rule', (tester) async {
    final m = SmartMemory();
    learn(m, 'Tea', 2);
    await open(tester, m);
    expect(find.text(T.get('smartMemoryEmpty')), findsOneWidget);
    expect(find.text(T.get('smartMemoryEmptyHint')), findsOneWidget);
  });
}
