import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/main.dart' show languageNotifier;
import 'package:keeptang/models/payment_account.dart';
import 'package:keeptang/onboarding/onboarding_config.dart';
import 'package:keeptang/onboarding/onboarding_flow.dart';
import 'package:keeptang/onboarding/onboarding_state.dart';
import 'package:keeptang/services/payment_account_store.dart';
import 'package:keeptang/screens/slip_import_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('OnboardingState', () {
    test('account flow includes auth, guest flow does not', () {
      final s = OnboardingState()..selectUserType(UserType.guest);
      expect(s.steps, isNot(contains(OnboardingStep.auth)));
      s.selectUserType(UserType.account);
      expect(s.steps, contains(OnboardingStep.auth));
    });

    test('cannot leave user type without a choice', () {
      final s = OnboardingState(start: OnboardingStep.userType);
      expect(s.next(), isFalse);
      s.selectUserType(UserType.guest);
      expect(s.next(), isTrue);
      expect(s.step, OnboardingStep.username);
    });

    test('username is mandatory, cannot be skipped, and is validated', () {
      final s = OnboardingState(
          userType: UserType.guest, start: OnboardingStep.username);
      expect(s.canSkip(OnboardingStep.username), isFalse);
      expect(s.skip(), isFalse);
      expect(s.next(), isFalse);
      for (final bad in ['', '   ', '!!!', 'a' * 41, 'a\u0000b']) {
        s.setUsername(bad);
        expect(s.next(), isFalse, reason: bad);
      }
      s.setUsername('  สมชาย  ');
      expect(OnboardingState.validateUsername('  สมชาย  '), isNull);
      expect(s.next(), isTrue);
      expect(s.step, OnboardingStep.theme);
    });

    test('identity comes first: user type, auth and username follow welcome',
        () {
      final s = OnboardingState()..selectUserType(UserType.account);
      expect(s.steps, [
        OnboardingStep.welcome,
        OnboardingStep.userType,
        OnboardingStep.auth,
        OnboardingStep.username,
        OnboardingStep.theme,
        OnboardingStep.categories,
        OnboardingStep.slips,
        OnboardingStep.payments,
        OnboardingStep.review,
        OnboardingStep.finish,
      ]);
    });

    test('where slips cannot be read, setup does not ask for any', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final s = OnboardingState(
          userType: UserType.guest, start: OnboardingStep.categories);
      expect(s.steps, isNot(contains(OnboardingStep.slips)));
      expect(s.next(), isTrue);
      expect(s.step, OnboardingStep.payments);
    });

    test('resumed setup (identity exists) skips user type and auth', () {
      final s = OnboardingState(
          identityReady: true,
          userType: UserType.account,
          start: OnboardingStep.categories);
      expect(s.steps, isNot(contains(OnboardingStep.userType)));
      expect(s.steps, isNot(contains(OnboardingStep.auth)));
      expect(s.steps, isNot(contains(OnboardingStep.username)));
      expect(s.steps.last, OnboardingStep.finish);
    });

    test('staged slip imports accumulate and add their new accounts', () {
      final s = OnboardingState();
      s.stageImport(
        [
          const StagedTransaction('tx1', {'amount': 10.0})
        ],
        [
          const StagedSlipPreview(
              imagePath: 'a.png', amountSatang: 1000, bank: 'KBank')
        ],
        [
          PaymentDraft(
              id: 'a1',
              type: PaymentAccountType.bank,
              name: 'KBank',
              balanceSatang: 5000,
              createdFromSlip: true),
        ],
      );
      s.stageImport(const [StagedTransaction('tx2', {})], const [], const []);
      expect(s.stagedTransactions.map((t) => t.id), ['tx1', 'tx2']);
      expect(s.stagedSlips.single.bank, 'KBank');
      expect(s.payments.single.createdFromSlip, isTrue);
    });

    test('optional steps can be skipped and keep defaults', () {
      final s = OnboardingState(
          userType: UserType.guest, start: OnboardingStep.categories);
      expect(s.skip(), isTrue);
      expect(s.step, OnboardingStep.slips);
      expect(s.skip(), isTrue);
      expect(s.step, OnboardingStep.payments);
      expect(s.skip(), isTrue);
      expect(s.step, OnboardingStep.review);
      expect(s.skip(), isFalse); // review is not skippable
      // Skipping categories keeps every default selected.
      expect(s.selectedCategoryCount, s.config.defaultCategories.length);
      expect(s.payments, isEmpty);
    });

    test('all defaults are preselected, deselect works, kinds are split', () {
      final s = OnboardingState();
      expect(s.isSelected('อาหาร'), isTrue);
      s.toggleDefault('อาหาร');
      expect(s.chosenCategories.any((c) => c.name == 'อาหาร'), isFalse);
      s.setAllDefaults(false);
      expect(s.chosenCategories, isEmpty);
      s.setAllDefaults(true);
      final kinds = s.chosenCategories.map((c) => c.kind).toSet();
      expect(kinds.length, 2);
    });

    test('custom category add / edit / delete with validation', () {
      final s = OnboardingState();
      expect(
          s.addCustomCategory('', CategoryKindX.expense), CategoryError.empty);
      expect(s.addCustomCategory('อาหาร', CategoryKindX.expense),
          CategoryError.duplicate);
      expect(s.addCustomCategory('ไม่ระบุ', CategoryKindX.expense),
          CategoryError.reserved);
      expect(s.addCustomCategory('a' * 31, CategoryKindX.expense),
          CategoryError.tooLong);
      expect(s.addCustomCategory('Pets', CategoryKindX.expense), isNull);
      expect(s.addCustomCategory('pets', CategoryKindX.income),
          CategoryError.duplicate);
      expect(s.editCustomCategory('Pets', 'Dogs'), isNull);
      expect(s.customCategories.single.name, 'Dogs');
      s.deleteCustomCategory('Dogs');
      expect(s.customCategories, isEmpty);
    });

    test('payment validation: balance mandatory, zero allowed, no duplicates',
        () {
      final s = OnboardingState();
      String? v(String name, String bal, {String? id}) => s.validatePayment(
          name: name,
          balanceText: bal,
          type: PaymentAccountType.bank,
          editingId: id);
      expect(v('', '0'), 'obPaymentNameEmpty');
      expect(v('KBank', ''), 'obBalanceInvalid');
      expect(v('KBank', '12.345'), 'obBalanceInvalid');
      // A new account never starts negative (it can go negative later, as
      // transactions are recorded).
      expect(v('KBank', '-1'), 'obBalanceInvalid');
      expect(v('KBank', '0'), isNull);
      s.upsertPayment(PaymentDraft(
          id: 'x',
          type: PaymentAccountType.bank,
          name: 'KBank',
          balanceSatang: 0));
      expect(v('kbank', '5'), 'obPaymentNameDuplicate');
      expect(v('kbank', '5', id: 'x'), isNull); // editing itself is fine
    });

    test('total balance sums satang exactly', () {
      final s = OnboardingState();
      for (final (i, b) in [(1, 10), (2, 20), (3, 30)]) {
        s.upsertPayment(PaymentDraft(
            id: '$i',
            type: PaymentAccountType.cash,
            name: 'n$i',
            balanceSatang: b));
      }
      expect(s.totalBalanceSatang, 60);
    });
  });

  group('PaymentAccountStore', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    PaymentAccount account(String id, String name, int bal) => PaymentAccount(
        id: id,
        ownerScope: 'guest:g',
        type: PaymentAccountType.bank,
        name: name,
        referenceBalanceSatang: bal,
        referenceAt: DateTime(2026, 6, 1));

    test('persists accounts, writes opening ledger once, mirrors names',
        () async {
      await PaymentAccountStore.saveAccounts([account('1', 'KBank', 500000)]);
      await PaymentAccountStore.saveAccounts(
          [account('1', 'KBank', 500000), account('2', 'Cash', 0)]);
      final loaded = await PaymentAccountStore.load();
      expect(loaded.map((a) => a.name), ['KBank', 'Cash']);
      final ledger = await PaymentAccountStore.loadLedger();
      expect(ledger.length, 2); // one opening entry per account, no repeats
      expect(
          ledger.every((e) => e.kind == BalanceAdjustmentKind.opening), isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('app_payments_list'),
          contains('KBank')); // dashboard compatibility
      expect(prefs.getString('app_payments_list'), contains('ไม่ระบุ'));
    });

    test('zero opening balance is stored', () async {
      await PaymentAccountStore.saveAccounts([account('1', 'Cash', 0)]);
      expect(
          (await PaymentAccountStore.load()).single.referenceBalanceSatang, 0);
    });

    test('adjustment appends audit history and keeps the old value', () async {
      final a = account('1', 'KBank', 100000);
      await PaymentAccountStore.saveAccounts([a]);
      final updated = await PaymentAccountStore.adjustBalance(
        account: a,
        newBalanceSatang: 90000,
        reason: ' paid cash ',
        effectiveAt: DateTime(2026, 6, 2),
      );
      expect(updated.referenceBalanceSatang, 90000);
      final ledger = await PaymentAccountStore.loadLedger();
      expect(ledger.length, 2);
      final adj = ledger.last;
      expect(adj.kind, BalanceAdjustmentKind.manual);
      expect(adj.previousBalanceSatang, 100000);
      expect(adj.deltaSatang, -10000);
      expect(adj.reason, 'paid cash');
      expect((await PaymentAccountStore.load()).single.referenceBalanceSatang,
          90000);
    });

    test('deleting an account removes its name from the list', () async {
      await PaymentAccountStore.saveAccounts(
          [account('1', 'A', 0), account('2', 'B', 0)]);
      await PaymentAccountStore.saveAccounts([account('2', 'B', 0)]);
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getString('app_payments_list')!;
      expect(list, isNot(contains('"A"')));
      expect(list, contains('"B"'));
    });
  });

  group('OnboardingFlow UI', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      languageNotifier.value = 'en';
    });
    tearDown(() => languageNotifier.value = 'th');

    Future<void> pumpFlow(WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: OnboardingFlow()));
      await tester.pumpAndSettle();
    }

    Future<void> toUserType(WidgetTester tester) async {
      await tester.tap(find.text('Get started'));
      await tester.pumpAndSettle();
    }

    testWidgets('welcome leads straight to the account choice', (tester) async {
      await pumpFlow(tester);
      expect(find.text('Track your money, simply'), findsOneWidget);
      expect(find.text('How would you like to start?'), findsNothing);
      await toUserType(tester);
      expect(find.text('How would you like to start?'), findsOneWidget);
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNull);
      await tester.tap(find.text('Guest'));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNotNull);
    });

    testWidgets('guest path reaches username, shows validation, no skip',
        (tester) async {
      await pumpFlow(tester);
      await toUserType(tester);
      await tester.tap(find.text('Guest'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('What should we call you?'), findsOneWidget);
      expect(find.text('Skip for now'), findsNothing);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('Please enter a name'), findsOneWidget);
      expect(find.text('What should we call you?'), findsOneWidget);
    });

    testWidgets(
        'leaving the slip step with nothing read leaves no badge behind, '
        'and coming back opens the slip page again', (tester) async {
      tester.view.physicalSize = const Size(900, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester
          .pumpWidget(const MaterialApp(home: OnboardingFlow(resume: true)));
      await tester.pumpAndSettle();
      // Past categories to the slip step.
      while (find.byKey(const ValueKey('slip-step-next')).evaluate().isEmpty) {
        final skip = find.text('Skip for now');
        await tester.tap(skip.evaluate().isNotEmpty
            ? skip.first
            : find.text('Continue').last);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byKey(const ValueKey('slip-step-next')));
      await tester.pumpAndSettle();
      // Accounts next: no slip badge on it, then on to the review.
      expect(find.byKey(const ValueKey('scan-badge')), findsNothing);
      await tester.tap(find.text('Skip for now').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('review-slips')), findsOneWidget);
      expect(find.byKey(const ValueKey('scan-badge')), findsNothing);

      // The review card takes the user back to the slip page itself.
      await tester.tap(find.byKey(const ValueKey('review-slips')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('slip-step-next')), findsOneWidget);
    });

    testWidgets(
        'finishing with unsaved slips shows them once; "next" there asks, '
        'then starts instead of going round to the review again',
        (tester) async {
      tester.view.physicalSize = const Size(900, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester
          .pumpWidget(const MaterialApp(home: OnboardingFlow(resume: true)));
      await tester.pumpAndSettle();
      while (find.byKey(const ValueKey('slip-step-next')).evaluate().isEmpty) {
        final skip = find.text('Skip for now');
        await tester.tap(skip.evaluate().isNotEmpty
            ? skip.first
            : find.text('Continue').last);
        await tester.pumpAndSettle();
      }
      // One slip read and waiting to be saved.
      tester
          .widget<SlipImportScreen>(find.byType(SlipImportScreen))
          .progress!
          .value = const SlipScanProgress(hasResults: true);
      await tester.tap(find.byKey(const ValueKey('slip-step-next')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('scan-badge')), findsOneWidget);
      await tester.tap(find.text('Skip for now').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('review-slips')), findsOneWidget);

      // Finish: the waiting slips are shown first.
      await tester.tap(find.text('Continue').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('slip-step-next')), findsOneWidget);

      // "Next" asks; keeping them stays on the slip page.
      await tester.tap(find.byKey(const ValueKey('slip-step-next')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('skip-slips-confirm')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('skip-slips-keep')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('slip-step-next')), findsOneWidget);

      // Skipping them closes the page for good: no badge, no loop.
      await tester.tap(find.byKey(const ValueKey('slip-step-next')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('skip-slips-confirm')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('slip-step-next')), findsNothing);
      expect(find.byKey(const ValueKey('scan-badge')), findsNothing);
    });
  });
}

// Alias so tests read naturally without importing the config enum twice.
typedef CategoryKindX = CategoryKind;
