import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../models/payment_account.dart';
import '../screens/account_screen.dart';
import '../screens/dashboard_screen.dart';
import '../screens/guest_setup_screen.dart';
import '../screens/splash_screen.dart';
import '../services/balance_fill_service.dart';
import '../services/account_service.dart';
import '../services/slips/duplicate_detector.dart';
import '../utils/l10n.dart';
import '../services/guest_service.dart';
import '../services/onboarding_service.dart';
import '../services/payment_account_store.dart';
import 'onboarding_config.dart';
import 'onboarding_state.dart';
import '../screens/slip_import_screen.dart';
import 'steps/basic_steps.dart';
import 'steps/categories_step.dart';
import 'steps/payments_step.dart';
import 'steps/review_steps.dart';
import '../widgets/scramble_text.dart';
import '../widgets/pattern_background.dart';

/// Hosts the whole onboarding flow. It owns side effects (auth, identity
/// creation, persistence); [OnboardingState] owns the rules.
class OnboardingFlow extends StatefulWidget {
  /// [resume] is used when an identity already exists but setup was not
  /// finished (e.g. the app was closed mid-way): it starts at the username.
  const OnboardingFlow({
    super.key,
    this.config = OnboardingConfig.standard,
    this.resume = false,
  });
  final OnboardingConfig config;
  final bool resume;

  @override
  State<OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends State<OnboardingFlow> {
  late final OnboardingState _state;
  bool _busy = false;
  String? _errorKey;

  /// True when the signed-in account was registered by this setup run and
  /// is therefore removed again if the user abandons setup.
  bool _freshAccount = false;
  final List<DuplicateProbe> _probes = [];

  // Slip reading lives in the flow, not in a route, so it keeps running while
  // the user moves on to the next steps.
  final _scan = ValueNotifier(const SlipScanProgress());
  bool _importMounted = false;
  bool _importVisible = false;
  int _importId = 0;
  StagedSetup? _importSetup;

  @override
  void initState() {
    super.initState();
    final isMember = AccountService.user != null;
    _state = OnboardingState(
      config: widget.config,
      userType:
          widget.resume ? (isMember ? UserType.account : UserType.guest) : null,
      identityReady: widget.resume,
      start: widget.resume ? OnboardingStep.categories : OnboardingStep.welcome,
      username: widget.resume
          ? (isMember
              ? AccountService.displayName
              : GuestService.username ?? '')
          : '',
    );
    _state.addListener(_onStateChanged);
    AccountService.isPendingNewAccount().then((v) {
      if (mounted) _freshAccount = v;
    });
  }

  /// The slip step IS the slip page: arriving on it opens the page (or
  /// brings back the one still reading).
  OnboardingStep? _seenStep;
  void _onStateChanged() {
    final step = _state.step;
    if (step != _seenStep) {
      _seenStep = step;
      if (step == OnboardingStep.slips) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _state.step == OnboardingStep.slips) _galleryImport();
        });
      }
    }
    setState(() {});
  }

  @override
  void dispose() {
    _scan.dispose();
    _state.dispose();
    super.dispose();
  }

  void _openApp() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const DashboardScreen()),
      (_) => false,
    );
  }

  void _toSplash() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const SplashScreen()),
      (_) => false,
    );
  }

  // ---- step handlers -------------------------------------------------

  Future<void> _continueFromUserType() async {
    if (_state.userType == UserType.guest) {
      if (AccountService.user != null) {
        // A signed-in member cannot also start a guest identity.
        _state.selectUserType(UserType.account);
        _state.goTo(OnboardingStep.username);
        return;
      }
      _state.goTo(OnboardingStep.username);
      return;
    }
    if (AccountService.user == null) {
      final ok = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => AccountScreen(
            embedded: true,
            startInRegister: true,
            onAuthenticated: (ctx) async => Navigator.of(ctx).pop(true),
          ),
        ),
      );
      if (ok != true || !mounted) return;
    }
    // Signing in on an existing account must not repeat onboarding.
    await GuestService.restoreCustomSettings();
    if (await OnboardingService.isCompleted()) {
      if (mounted) _toSplash();
      return;
    }
    _freshAccount = await AccountService.isPendingNewAccount();
    _state.setUsername(AccountService.displayName);
    // A new account that set its name on the sign-up form skips the name
    // step and goes straight to the theme.
    final typedName = AccountService.user?.displayName?.trim() ?? '';
    if (_freshAccount && typedName.isNotEmpty) {
      _state.goTo(OnboardingStep.theme);
      return;
    }
    _state.goTo(OnboardingStep.username);
  }

  /// Creates (or renames) the identity, then moves on to the setup steps.
  /// Safe to retry and to come back to.
  Future<void> _saveUsername() async {
    if (_busy) return;
    final name = _state.username.trim();
    setState(() {
      _busy = true;
      _errorKey = null;
    });
    try {
      if (!widget.resume) {
        if (_state.userType == UserType.account) {
          await AccountService.updateDisplayName(name);
        } else if (!GuestService.hasActiveGuest) {
          await GuestService.createGuest(name);
        } else {
          await GuestService.setUsername(name);
        }
      } else if (AccountService.user != null) {
        await AccountService.updateDisplayName(name);
      } else {
        await GuestService.setUsername(name);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _errorKey = 'obSaveFailed';
        });
      }
      return;
    }
    if (mounted) {
      setState(() => _busy = false);
      _state.goTo(
          widget.resume ? OnboardingStep.categories : OnboardingStep.theme);
    }
  }

  /// Last step before the finish screen: write everything chosen during
  /// setup. Safe to retry.
  Future<void> _finishSetup() async {
    if (_busy) return;
    if (_importMounted) {
      // Slips are still being read or wait for confirmation: show them first.
      setState(() => _importVisible = true);
      return;
    }
    setState(() {
      _busy = true;
      _errorKey = null;
    });
    try {
      await _persistSetup();
      await OnboardingService.markCompleted();
      await AccountService.confirmNewAccount();
      _freshAccount = false;
      if (mounted) _state.goTo(OnboardingStep.finish);
    } catch (_) {
      if (mounted) setState(() => _errorKey = 'obFinishFailed');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Writes categories and accounts. Idempotent, so it can run both before
  /// a slip import and again at finish.
  Future<void> _persistSetup() async {
    await OnboardingService.saveCategories(
      _state.chosenCategories,
      reservedName: _state.config.reservedCategoryName,
    );
    final existing = await PaymentAccountStore.load();
    final byId = {for (final a in existing) a.id: a};
    final now = DateTime.now();
    final scope = GuestService.workspaceScope;
    final accounts = <PaymentAccount>[
      // Accounts created earlier are kept.
      ...existing.where((a) => !_state.payments.any((p) => p.id == a.id)),
      for (final p in _state.payments)
        byId[p.id]?.copyWith(
              type: p.type,
              name: p.name,
              bankName: p.bankName,
            ) ??
            PaymentAccount(
              id: p.id,
              ownerScope: scope,
              type: p.type,
              name: p.name,
              bankName: p.bankName,
              referenceBalanceSatang: p.balanceSatang,
              referenceAt: now,
              createdFromSlip: p.createdFromSlip,
            ),
    ];
    await PaymentAccountStore.saveAccounts(accounts, now: now);
    await OnboardingService.setAutoScan(_state.autoScanEnabled);

    // Slip transactions confirmed earlier, written now that a workspace
    // exists. Fixed ids make a retry overwrite rather than duplicate.
    final staged = _state.stagedTransactions;
    final col = GuestService.activeDocument.collection('transactions');
    for (var i = 0; i < staged.length; i += 400) {
      final batch = FirebaseFirestore.instance.batch();
      for (final t in staged.skip(i).take(400)) {
        batch.set(col.doc(t.id), t.data);
      }
      await batch.commit().timeout(const Duration(seconds: 25));
    }
    // The balances typed for the new accounts show on the main page: each
    // gets one carried-balance entry = balance - what its slips add up to.
    await BalanceFillService.syncAll(
        accounts.where((a) => _state.payments.any((p) => p.id == a.id)));
  }

  Future<void> _galleryImport() async {
    if (_importMounted) {
      // A scan is already running or waiting for confirmation: come back to
      // it instead of starting over and losing it.
      setState(() => _importVisible = true);
      return;
    }
    final prefs = _state;
    final accounts = [
      for (final p in prefs.payments)
        PaymentAccount(
          id: p.id,
          ownerScope: '',
          type: p.type,
          name: p.name,
          bankName: p.bankName,
          referenceBalanceSatang: p.balanceSatang,
          referenceAt: DateTime.now(),
          createdFromSlip: p.createdFromSlip,
        ),
    ];
    final chosen = prefs.chosenCategories;
    setState(() {
      _importSetup = StagedSetup(
        accounts: accounts,
        categories: [for (final c in chosen) c.name],
        kinds: {for (final c in chosen) c.name: c.kind},
        priorProbes: List.of(_probes),
      );
      _importId++;
      _scan.value = const SlipScanProgress();
      _importMounted = true;
      _importVisible = true;
    });
  }

  void _importResult(StagedImportResult result) {
    _probes.addAll(result.probes);
    _state.stageImport(result.transactions, result.slips, result.newAccounts);
    _endImport();
    if (_state.step == OnboardingStep.slips) _state.next();
  }

  void _endImport() {
    _scan.value = const SlipScanProgress();
    setState(() {
      _importMounted = false;
      _importVisible = false;
    });
  }

  /// Leaves the import screen. Reading or unconfirmed slips keep it alive in
  /// the background; an idle one is dropped.
  void _closeImport() {
    final p = _scan.value;
    if (!p.reading && !p.hasResults) {
      _endImport();
    } else {
      setState(() => _importVisible = false);
    }
    // Back from the slip step's page is back from the step.
    if (_state.step == OnboardingStep.slips) _back();
  }

  /// "Next" while reading: go on with setup, reading continues.
  Future<void> _importNext() async {
    final p = _scan.value;
    // Opened by "finish" on the review because slips were waiting: "next"
    // now means start without them (after asking), not back to the review
    // and round again.
    if (_state.step == OnboardingStep.review) {
      if ((p.reading || p.hasResults) && !await _confirmSkipSlips()) return;
      if (!mounted) return;
      _endImport();
      await _finishSetup();
      return;
    }
    // Nothing reading and nothing to confirm: the page is closed, so no
    // badge for it stays on the next steps.
    if (!p.reading && !p.hasResults) {
      _endImport();
    } else {
      setState(() => _importVisible = false);
    }
    if (_state.step == OnboardingStep.slips) _state.next();
  }

  Widget _scanBadge() {
    final scheme = Theme.of(context).colorScheme;
    return Positioned(
      key: const ValueKey('scan-badge'),
      top: MediaQuery.paddingOf(context).top + kToolbarHeight + 4,
      right: 16,
      child: ValueListenableBuilder<SlipScanProgress>(
        valueListenable: _scan,
        builder: (context, p, _) => Tooltip(
          message: T.get('obReadingSlips'),
          child: Material(
            color: scheme.surfaceContainerHighest,
            elevation: 3,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => setState(() => _importVisible = true),
              child: SizedBox(
                width: 44,
                height: 44,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 38,
                      height: 38,
                      child: CircularProgressIndicator(
                        strokeWidth: 3,
                        value: p.reading ? p.fraction : 1,
                      ),
                    ),
                    Icon(p.reading ? Icons.edit_rounded : Icons.check_rounded,
                        size: 16, color: scheme.primary),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ---- abandoning setup ------------------------------------------------

  Future<bool> _confirmSkipSlips() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(T.get('obSkipSlipsTitle')),
        content: Text(T.get('obSkipSlipsBody')),
        actions: [
          TextButton(
              key: const ValueKey('skip-slips-keep'),
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(T.get('obSkipSlipsKeep'))),
          FilledButton(
              key: const ValueKey('skip-slips-confirm'),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(T.get('obSkipSlipsConfirm'))),
        ],
      ),
    );
    return ok == true;
  }

  Future<bool> _confirmDiscard() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: ScrambleText(T.get('obCancelSetupTitle')),
        content: ScrambleText(T.get(
            _freshAccount ? 'obCancelSetupAccount' : 'obCancelSetupGuest')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: ScrambleText(T.get('obKeepSetup'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: ScrambleText(T.get('obCancelSetupConfirm'))),
        ],
      ),
    );
    return ok == true;
  }

  /// Leaves a half-finished setup. An identity this run created is removed
  /// again (Firebase account included) so nothing orphaned is left behind.
  Future<void> _abandonSetup() async {
    if (!await _confirmDiscard() || !mounted) return;
    setState(() => _busy = true);
    try {
      if (_freshAccount) {
        await AccountService.discardPendingNewAccount();
      } else if (AccountService.user == null && GuestService.hasActiveGuest) {
        await GuestService.deleteCurrentGuest();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: ScrambleText(T.get('obDiscardFailed'))));
      }
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const OnboardingFlow()),
      (_) => false,
    );
  }

  void _back() {
    if (_busy) return;
    final s = _state;
    if (widget.resume && s.step == OnboardingStep.categories) {
      _abandonSetup(); // nowhere earlier to go: offer to cancel setup
      return;
    }
    if (s.step == OnboardingStep.username &&
        !widget.resume &&
        s.userType == UserType.account) {
      if (_freshAccount) {
        // Backing out after registering removes the new account.
        _abandonBackToUserType();
        return;
      }
      s.goTo(OnboardingStep.userType); // auth already done: skip it
      return;
    }
    s.back();
  }

  Future<void> _abandonBackToUserType() async {
    if (!await _confirmDiscard() || !mounted) return;
    setState(() => _busy = true);
    try {
      await AccountService.discardPendingNewAccount();
      _freshAccount = false;
      if (mounted) _state.goTo(OnboardingStep.userType);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: ScrambleText(T.get('obDiscardFailed'))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _state;
    final body = switch (s.step) {
      OnboardingStep.welcome => WelcomeStep(
          key: const ValueKey('welcome'),
          config: widget.config,
          onStart: s.next,
          onSignIn: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const AccountScreen())),
          onRestore: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const GuestSetupScreen())),
        ),
      OnboardingStep.userType || OnboardingStep.auth => UserTypeStep(
          key: const ValueKey('type'),
          state: s,
          onContinue: _continueFromUserType,
          onBack: _back,
        ),
      OnboardingStep.username => UsernameStep(
          key: const ValueKey('name'),
          state: s,
          busy: _busy,
          errorKey: _errorKey,
          onContinue: _saveUsername,
          onBack: _back,
        ),
      OnboardingStep.theme => ThemeStep(
          key: const ValueKey('theme'),
          state: s,
          onContinue: s.next,
          onBack: _back,
        ),
      OnboardingStep.categories => CategoriesStep(
          key: const ValueKey('cats'),
          state: s,
          onContinue: s.next,
          onSkip: s.skip,
          onBack: _back,
        ),
      OnboardingStep.payments => PaymentsStep(
          key: const ValueKey('pay'),
          state: s,
          onContinue: s.next,
          onSkip: s.skip,
          onBack: _back,
        ),
      // Covered by the slip page (see [_onStateChanged]).
      OnboardingStep.slips => const PatternBackground(
          key: ValueKey('slips'),
          pattern: BgPattern.grid,
          child: SizedBox.expand(),
        ),
      OnboardingStep.review => ReviewStep(
          key: const ValueKey('review'),
          state: s,
          busy: _busy,
          errorKey: _errorKey,
          onFinish: _finishSetup,
          onBack: _back,
          onEdit: s.goTo,
        ),
      OnboardingStep.finish => FinishStep(
          key: const ValueKey('finish'),
          isGuest: s.userType == UserType.guest,
          onEnter: _openApp,
        ),
    };
    return PopScope(
      // Back inside the flow goes to the previous step, never silently
      // out of onboarding mid-setup.
      canPop: s.step == OnboardingStep.welcome && !_importVisible,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_importVisible) {
          _closeImport();
        } else if (s.step != OnboardingStep.finish) {
          _back();
        }
      },
      child: Stack(
        children: [
          Positioned.fill(
            key: const ValueKey('flow-body'),
            child: AnimatedSwitcher(
              // "Reduce motion": steps change without sliding.
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 320),
              switchInCurve: Curves.easeOutCubic,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                          begin: const Offset(.06, 0), end: Offset.zero)
                      .animate(animation),
                  child: child,
                ),
              ),
              child: body,
            ),
          ),
          if (_importMounted && !_importVisible) _scanBadge(),
          if (_importMounted)
            Positioned.fill(
              // Keyed: the badge above comes and goes, and without a key the
              // import screen (and the scan it is running) would be matched
              // by position to the wrong child and rebuilt from scratch.
              key: ValueKey('import-host$_importId'),
              child: Offstage(
                offstage: !_importVisible,
                child: SlipImportScreen(
                  key: ValueKey('import$_importId'),
                  autoScanEnabled: s.autoScanEnabled,
                  onAutoScanChanged: s.setAutoScan,
                  stepNumber: s.stepNumber,
                  stepCount: s.stepCount,
                  staged: _importSetup,
                  progress: _scan,
                  onNext: _importNext,
                  onClose: _closeImport,
                  onResult: _importResult,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
