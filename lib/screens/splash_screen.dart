import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/account_service.dart';
import '../onboarding/onboarding_flow.dart';
import '../services/guest_service.dart';
import '../services/home_widget_service.dart';
import '../services/noah_sync_service.dart';
import '../services/onboarding_service.dart';
import '../services/payment_chart_data.dart';
import '../services/phone_first.dart';
import '../services/slips/slip_inbox_service.dart';
import '../utils/app_tokens.dart';
import 'account_screen.dart';
import 'dashboard_screen.dart';
import '../widgets/dashboard_skeleton.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  PaymentStyles? _styles;
  bool _hasError = false;
  bool _openWorkspace = false;
  bool _resumeOnboarding = false;
  bool _signedOutAccountUser = false;

  /// Somebody's page is on its way from the network. New users and
  /// unfinished setups wait on a plain page instead.
  bool _loadingPage = false;

  /// The picture the phone shows while it starts the app stays up until the
  /// first page is there, but not for long: then the page's outline says that
  /// something is being fetched.
  static const _pictureAtMost = Duration(milliseconds: 500);
  Timer? _pictureTimer;
  bool _pictureKept = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.deferFirstFrame();
    _pictureKept = true;
    _pictureTimer = Timer(_pictureAtMost, _letPictureGo);
    _prepareAndNavigate();
  }

  void _letPictureGo() {
    if (!_pictureKept) return;
    _pictureKept = false;
    _pictureTimer?.cancel();
    WidgetsBinding.instance.allowFirstFrame();
  }

  @override
  void dispose() {
    _letPictureGo();
    super.dispose();
  }

  Future<void> _prepareAndNavigate() async {
    try {
      final entries = await _prepareAccount();
      if (!mounted) return;

      if (!_openWorkspace) {
        // Nobody's data is open: the home-screen widget must not show any
        // (it may still hold figures from before, say after a crash).
        unawaited(HomeWidgetService.clear());
        unawaited(NoahSyncService.clear());
      }
      final Widget destination;
      if (_resumeOnboarding) {
        destination = const OnboardingFlow(resume: true);
      } else if (_openWorkspace) {
        destination = DashboardScreen(
          initialSnapshot: entries?.data,
          initialPaymentStyles: _styles,
          ready: entries?.ready,
        );
      } else if (_signedOutAccountUser) {
        destination = const AccountScreen();
      } else {
        destination = const OnboardingFlow();
      }
      Navigator.of(context).pushReplacement(
        PageRouteBuilder<void>(
          pageBuilder: (context, animation, secondaryAnimation) => destination,
          // The page was drawn in outline already, in the same places: it
          // only has to fill in.
          transitionsBuilder: (context, animation, secondaryAnimation, child) =>
              FadeTransition(opacity: animation, child: child),
          transitionDuration: _pictureKept
              ? Duration.zero
              : AppMotion.duration(context, AppMotion.medium),
        ),
      );
      _letPictureGo();
    } catch (error, stackTrace) {
      FlutterError.reportError(FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'KeepTang splash screen',
      ));
      if (mounted) setState(() => _hasError = true);
      _letPictureGo();
    }
  }

  Future<Opened<QuerySnapshot>?> _prepareAccount() async {
    await GuestService.loadSavedGuest();
    await AccountService.restoreSession();
    await SlipInboxService.migrateLegacy(
        GuestService.hasActiveGuest ? GuestService.guestScope : null);
    final member = AccountService.user != null;
    _openWorkspace = member ||
        (GuestService.hasActiveGuest && !await AccountService.prefersAccount());
    if (!_openWorkspace) {
      _signedOutAccountUser = await AccountService.prefersAccount();
      return null;
    }
    return Opening<QuerySnapshot>(
      onPhone: () async {
        if (!await OnboardingService.isCompleted()) return null;
        final kept = await GuestService.entriesOnPhone();
        if (kept != null) {
          _styles = await PaymentStyles.load();
        } else if (mounted) {
          setState(() => _loadingPage = true);
        }
        return kept;
      },
      confirm: () async {
        if (!member) {
          // The Firestore rules open a guest workspace only to its owners.
          await GuestService.ensureGuestAccess();
          await GuestService.finishPendingLegacyMigration();
        }
        await GuestService.restoreCustomSettings();
      },
      fromCloud: _fromCloud,
    ).open();
  }

  /// A first opening on this phone.
  Future<QuerySnapshot?> _fromCloud() async {
    if (!await OnboardingService.isCompleted()) {
      // Identity exists but setup was never finished: resume onboarding.
      _resumeOnboarding = true;
      return null;
    }
    _styles = await PaymentStyles.load();
    if (mounted) setState(() => _loadingPage = true);
    try {
      return await GuestService.activeDocument
          .collection('transactions')
          .orderBy('date', descending: true)
          .get()
          .timeout(const Duration(seconds: 8));
    } catch (error) {
      // The dashboard stream still opens if the device is offline or the
      // initial read fails. It can show cached data or retry after launch.
      debugPrint('Could not preload dashboard transactions: $error');
      return null;
    }
  }

  void _retry() {
    setState(() {
      _hasError = false;
      _loadingPage = false;
    });
    _prepareAndNavigate();
  }

  @override
  Widget build(BuildContext context) {
    final page = _loadingPage
        ? const DashboardSkeleton()
        : const Scaffold(body: SizedBox.expand());
    if (!_hasError) return page;
    return GestureDetector(
      onTap: _retry,
      behavior: HitTestBehavior.opaque,
      child: AbsorbPointer(child: page),
    );
  }
}
