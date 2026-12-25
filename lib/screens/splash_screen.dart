import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/account_service.dart';
import '../onboarding/onboarding_flow.dart';
import '../services/guest_service.dart';
import '../services/home_widget_service.dart';
import '../services/noah_sync_service.dart';
import '../main.dart' show languageNotifier;
import '../services/onboarding_service.dart';
import '../services/payment_chart_data.dart';
import '../services/slips/slip_inbox_service.dart';
import '../utils/l10n.dart';
import 'account_screen.dart';
import 'dashboard_screen.dart';
import '../widgets/dashboard_skeleton.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  /// The main page's chart (every account at its balance), in the order the
  /// dashboard draws it. It is filled clockwise by [_slices]; nothing is
  /// reordered or restarted while it grows, and it ends exactly as the
  /// dashboard's own chart looks, so the hand-over changes nothing.
  List<ChartSlice> _chartSlices = const [];
  PaymentStyles? _styles;
  late final AnimationController _slices = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  double? _finalBalance;
  bool _hasError = false;
  bool _openWorkspace = false;
  bool _resumeOnboarding = false;
  bool _signedOutAccountUser = false;

  /// The balance donut is only a loading screen for a finished workspace;
  /// new users and unfinished setups never see it.
  bool _showDonut = false;

  @override
  void initState() {
    super.initState();
    _prepareAndNavigate();
  }

  @override
  void dispose() {
    _slices.dispose();
    super.dispose();
  }

  Future<void> _prepareAndNavigate() async {
    try {
      final minimumDisplayTime =
          Future<void>.delayed(const Duration(milliseconds: 420));
      final accountLoad = _prepareAccount();
      final initialSnapshot = await accountLoad;
      await minimumDisplayTime;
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
          initialSnapshot: initialSnapshot,
          initialPaymentStyles: _styles,
        );
      } else if (_signedOutAccountUser) {
        destination = const AccountScreen();
      } else {
        destination = const OnboardingFlow();
      }
      Navigator.of(context).pushReplacement(
        PageRouteBuilder<void>(
          pageBuilder: (context, animation, secondaryAnimation) => destination,
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final eased = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            );
            return FadeTransition(
              opacity: eased,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.018),
                  end: Offset.zero,
                ).animate(eased),
                child: child,
              ),
            );
          },
          transitionDuration: const Duration(milliseconds: 520),
        ),
      );
    } catch (error, stackTrace) {
      FlutterError.reportError(FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'KeepTang splash screen',
      ));
      if (mounted) setState(() => _hasError = true);
    }
  }

  Future<QuerySnapshot?> _prepareAccount() async {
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

    if (!member) {
      // The Firestore rules open a guest workspace only to its owners.
      await GuestService.ensureGuestAccess();
      await GuestService.finishPendingLegacyMigration();
    }
    await GuestService.restoreCustomSettings();
    if (!await OnboardingService.isCompleted()) {
      // Identity exists but setup was never finished: resume onboarding.
      _resumeOnboarding = true;
      return null;
    }
    _styles = await PaymentStyles.load();
    if (mounted) setState(() => _showDonut = true);

    try {
      final snapshot = await GuestService.activeDocument
          .collection('transactions')
          .orderBy('date', descending: true)
          .get()
          .timeout(const Duration(seconds: 8));
      await _animateTransactionSlices(snapshot);
      return snapshot;
    } catch (error) {
      // The dashboard stream still opens if the device is offline or the
      // initial read fails. It can show cached data or retry after launch.
      debugPrint('Could not preload dashboard transactions: $error');
      return null;
    }
  }

  Future<void> _animateTransactionSlices(QuerySnapshot snapshot) async {
    final styles = _styles ?? await PaymentStyles.load();
    final slices = mainChartSlices(
      snapshot.docs.map((d) => Map<String, dynamic>.from(d.data() as Map)),
      styles,
    );
    if (!mounted) return;
    setState(() {
      _chartSlices = slices;
      _finalBalance = slices.fold<double>(0, (t, s) => t + s.signed);
    });
    if (slices.isEmpty) return;
    // One continuous 0 -> 1 run; with "remove animations" it is just there.
    if (MediaQuery.maybeDisableAnimationsOf(context) == true) {
      _slices.value = 1;
    } else {
      await _slices.forward();
    }
  }

  List<PieChartSectionData> _buildChartSections(Color emptyColor) {
    final total = _chartSlices.fold<double>(0, (t, s) => t + s.value);
    if (total <= 0) {
      return [
        PieChartSectionData(
          color: emptyColor,
          value: 1,
          title: '',
          radius: 65,
        ),
      ];
    }

    // The ring fills clockwise: slice i takes whatever part of the filled
    // arc falls inside it; the rest of the ring stays as the empty track.
    final filled = total * Curves.easeInOutCubic.transform(_slices.value);
    final money =
        NumberFormat('#,##0.00', languageNotifier.value == 'th' ? 'th' : 'en');
    final sections = <PieChartSectionData>[];
    var start = 0.0;
    for (final slice in _chartSlices) {
      final shown = (filled - start).clamp(0.0, slice.value);
      final percentage = slice.value / total * 100;
      start += slice.value;
      if (shown <= 0) continue;
      // Same label rule as the dashboard: it must fit inside its slice.
      final arc = 2 * 3.141592653589793 * (54 + 65 / 2) * percentage / 100;
      final showLabel = arc >= 46;
      sections.add(PieChartSectionData(
        color: slice.color,
        value: shown,
        title: '',
        radius: 65,
        // The label appears once its slice is (almost) complete.
        badgeWidget: percentage >= 6 && shown >= slice.value * .98
            ? Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(slice.icon, color: Colors.white, size: 18),
                  const SizedBox(height: 2),
                  if (showLabel)
                    SizedBox(
                      width: (arc - 8).clamp(0.0, 76.0),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          money.format(slice.signed),
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              )
            : const SizedBox.shrink(),
        badgePositionPercentageOffset: 0.5,
      ));
    }
    if (filled < total) {
      sections.add(PieChartSectionData(
        color: emptyColor,
        value: total - filled,
        title: '',
        radius: 65,
      ));
    }
    return sections;
  }

  void _retry() {
    setState(() {
      _hasError = false;
      _showDonut = false;
      _finalBalance = null;
      _slices.value = 0;
      _chartSlices = const [];
    });
    _prepareAndNavigate();
  }

  /// The centre of the chart, as the dashboard draws it: "balance" and the
  /// total, counting up while the ring fills.
  Widget _buildLoadingCenter(BuildContext context) {
    final locale = languageNotifier.value == 'th' ? 'th' : 'en';
    final shown = _finalBalance == null
        ? null
        : _finalBalance! * Curves.easeInOutCubic.transform(_slices.value);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          T.get('allAccounts'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
              fontSize: 11, fontWeight: FontWeight.w700, color: Colors.grey),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            shown == null
                ? '--'
                : NumberFormat.currency(
                    locale: locale,
                    symbol: '\u0e3f',
                    decimalDigits: 2,
                  ).format(shown),
            maxLines: 1,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }

  Widget _buildPieChartFlightShuttle(
    BuildContext flightContext,
    Animation<double> animation,
    HeroFlightDirection direction,
    BuildContext fromHeroContext,
    BuildContext toHeroContext,
  ) {
    final fromHero = fromHeroContext.widget as Hero;
    final toHero = toHeroContext.widget as Hero;
    if (direction != HeroFlightDirection.push) return toHero.child;

    final easedAnimation =
        CurveTween(curve: Curves.easeInOutCubic).animate(animation);
    final sourceOpacity =
        Tween<double>(begin: 1, end: 0).animate(easedAnimation);
    final destinationOpacity =
        Tween<double>(begin: 0, end: 1).animate(easedAnimation);

    return Stack(
      fit: StackFit.expand,
      children: [
        FadeTransition(opacity: sourceOpacity, child: fromHero.child),
        FadeTransition(opacity: destinationOpacity, child: toHero.child),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chart = GestureDetector(
      onTap: _hasError ? _retry : null,
      child: Hero(
        tag: 'keepTangDashboardPieChart',
        flightShuttleBuilder: _buildPieChartFlightShuttle,
        // A Material so the centre text has no "no Material" underline.
        child: Material(
          type: MaterialType.transparency,
          child: SizedBox.square(
            dimension: 220,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Every frame comes from the one controller, so the chart's own
                // implicit animation is off (it would restart on each frame).
                AnimatedBuilder(
                  animation: _slices,
                  builder: (context, _) => PieChart(
                    PieChartData(
                      sectionsSpace: 2,
                      centerSpaceRadius: 54,
                      sections: _buildChartSections(
                        theme.colorScheme.surfaceContainerHighest,
                      ),
                    ),
                    duration: Duration.zero,
                  ),
                ),
                IgnorePointer(
                  child: SizedBox(
                    width: 104,
                    child: AnimatedBuilder(
                      animation: _slices,
                      builder: (context, _) => _buildLoadingCenter(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // A finished workspace loads inside the dashboard's own layout, with the
    // live balance chart in its place; anything else waits on a blank page.
    if (_showDonut) return DashboardSkeleton(chart: chart);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: GestureDetector(
        onTap: _hasError ? _retry : null,
        behavior: HitTestBehavior.opaque,
        child: const SizedBox.expand(),
      ),
    );
  }
}
