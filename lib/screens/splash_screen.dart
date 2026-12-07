import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/account_service.dart';
import '../onboarding/onboarding_flow.dart';
import '../services/guest_service.dart';
import '../services/onboarding_service.dart';
import '../services/slip_inbox_service.dart';
import '../utils/l10n.dart';
import 'account_screen.dart';
import 'dashboard_screen.dart';
import '../widgets/scramble_text.dart';
import '../widgets/dashboard_skeleton.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const _defaultCategoryIcons = <String, IconData>{
    'อาหาร': Icons.restaurant,
    'เดินทาง': Icons.directions_car,
    'ช้อปปิ้ง': Icons.shopping_bag,
    'บิล/ค่าใช้จ่าย': Icons.receipt,
    'เงินเดือน/รายรับ': Icons.account_balance_wallet,
    'ความบันเทิง': Icons.movie,
    'สุขภาพ/พยาบาล': Icons.medical_services,
    'ที่อยู่อาศัย': Icons.home,
    'การศึกษา': Icons.school,
    'การลงทุน': Icons.trending_up,
    'อื่นๆ': Icons.category,
  };

  static const _defaultCategoryColors = <String, Color>{
    'อาหาร': Colors.orange,
    'เดินทาง': Colors.blue,
    'ช้อปปิ้ง': Colors.purple,
    'บิล/ค่าใช้จ่าย': Colors.redAccent,
    'เงินเดือน/รายรับ': Colors.green,
    'ความบันเทิง': Colors.pink,
    'สุขภาพ/พยาบาล': Colors.cyan,
    'ที่อยู่อาศัย': Colors.brown,
    'การศึกษา': Colors.indigo,
    'การลงทุน': Colors.teal,
    'อื่นๆ': Colors.blueGrey,
  };

  static const _selectableCategoryIcons = <IconData>[
    Icons.restaurant,
    Icons.directions_car,
    Icons.shopping_bag,
    Icons.receipt,
    Icons.account_balance_wallet,
    Icons.movie,
    Icons.medical_services,
    Icons.home,
    Icons.school,
    Icons.trending_up,
    Icons.pets,
    Icons.fitness_center,
    Icons.flight,
    Icons.sports_esports,
    Icons.phone_android,
    Icons.build,
    Icons.card_giftcard,
    Icons.category,
  ];

  /// This month's totals per category, biggest first. The slices are drawn
  /// from this fixed order and filled one after another by [_slices], so
  /// nothing is reordered or restarted while the chart grows.
  final Map<String, double> _loadingTotals = {};
  late final AnimationController _slices = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  double? _finalBalance;
  final Map<String, Color> _savedCategoryColors = {};
  final Map<String, int> _savedCategoryIconCodes = {};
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

      final Widget destination;
      if (_resumeOnboarding) {
        destination = const OnboardingFlow(resume: true);
      } else if (_openWorkspace) {
        destination = DashboardScreen(initialSnapshot: initialSnapshot);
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

    if (!member) await GuestService.finishPendingLegacyMigration();
    await GuestService.restoreCustomSettings();
    if (!await OnboardingService.isCompleted()) {
      // Identity exists but setup was never finished: resume onboarding.
      _resumeOnboarding = true;
      return null;
    }
    await _loadSavedCategoryStyles();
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

  Future<void> _loadSavedCategoryStyles() async {
    final preferences = await SharedPreferences.getInstance();
    final savedColors = preferences.getString(
        GuestService.workspacePreferenceKey('app_category_color_values'));
    final savedIcons = preferences.getString(
        GuestService.workspacePreferenceKey('app_category_icon_codes'));

    try {
      if (savedColors != null) {
        final decoded = jsonDecode(savedColors);
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            if (entry.value is int) {
              _savedCategoryColors[entry.key.toString()] =
                  Color(entry.value as int);
            }
          }
        }
      }
      if (savedIcons != null) {
        final decoded = jsonDecode(savedIcons);
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            if (entry.value is int) {
              _savedCategoryIconCodes[entry.key.toString()] =
                  entry.value as int;
            }
          }
        }
      }
    } catch (error) {
      debugPrint('Could not restore loading chart styles: $error');
    }
  }

  Future<void> _animateTransactionSlices(QuerySnapshot snapshot) async {
    var balance = 0.0;
    for (final document in snapshot.docs) {
      final data = Map<String, dynamic>.from(
        document.data() as Map<String, dynamic>,
      );
      if (data['deletedAt'] != null || data['hiddenFromDashboard'] == true) {
        continue;
      }

      final amount = data['amount'];
      if (amount is! num) continue;
      final isExpense = data['isExpense'] == 1 || data['isExpense'] == true;
      balance += isExpense ? -amount.toDouble() : amount.toDouble();
    }
    if (!mounted) return;
    _finalBalance = balance;

    final transactions = <_LoadingTransaction>[];
    DateTime? latestDate;
    for (final document in snapshot.docs) {
      final data = Map<String, dynamic>.from(
        document.data() as Map<String, dynamic>,
      );
      if (data['deletedAt'] != null || data['hiddenFromDashboard'] == true) {
        continue;
      }

      final category = data['category'] as String? ?? 'อื่นๆ';
      final rawAmount = data['amount'];
      final rawDate = data['date'];
      if (rawAmount is! num || rawDate is! String) continue;
      final date = DateTime.tryParse(rawDate);
      if (date == null) continue;

      if (latestDate == null || date.isAfter(latestDate)) latestDate = date;
      final amount = rawAmount.toDouble();
      if (amount <= 0) continue;
      transactions.add(
        _LoadingTransaction(category: category, amount: amount, date: date),
      );
    }

    final newestTransactionDate = latestDate;
    if (newestTransactionDate == null || !mounted) return;
    final currentMonthTransactions = transactions
        .where((transaction) =>
            transaction.date.year == newestTransactionDate.year &&
            transaction.date.month == newestTransactionDate.month &&
            transaction.category != 'transfer')
        .toList();
    if (currentMonthTransactions.isEmpty) return;

    final totals = <String, double>{};
    for (final transaction in currentMonthTransactions) {
      totals.update(transaction.category, (t) => t + transaction.amount,
          ifAbsent: () => transaction.amount);
    }
    final sorted = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (!mounted) return;
    setState(() {
      _loadingTotals
        ..clear()
        ..addEntries(sorted);
    });
    // One continuous 0 -> 1 run; with "remove animations" it is just there.
    if (MediaQuery.maybeDisableAnimationsOf(context) == true) {
      _slices.value = 1;
    } else {
      await _slices.forward();
    }
  }

  Color _categoryColor(String category) =>
      _savedCategoryColors[category] ??
      _defaultCategoryColors[category] ??
      Colors.red;

  IconData _categoryIcon(String category) {
    final savedCode = _savedCategoryIconCodes[category];
    if (savedCode != null) {
      for (final icon in _selectableCategoryIcons) {
        if (icon.codePoint == savedCode) return icon;
      }
    }
    return _defaultCategoryIcons[category] ?? Icons.help_outline;
  }

  List<PieChartSectionData> _buildChartSections(Color emptyColor) {
    final total = _loadingTotals.values.fold<double>(
      0,
      (totalSoFar, value) => totalSoFar + value,
    );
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
    final sections = <PieChartSectionData>[];
    var start = 0.0;
    for (final entry in _loadingTotals.entries) {
      final shown = (filled - start).clamp(0.0, entry.value);
      final percentage = entry.value / total * 100;
      start += entry.value;
      if (shown <= 0) continue;
      sections.add(PieChartSectionData(
        color: _categoryColor(entry.key),
        value: shown,
        title: '',
        radius: 65,
        // The label appears once its slice is (almost) complete.
        badgeWidget: percentage >= 6 && shown >= entry.value * .98
            ? Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(_categoryIcon(entry.key), color: Colors.white, size: 18),
                  const SizedBox(height: 2),
                  Text(
                    '${percentage.toStringAsFixed(0)}%',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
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
      _loadingTotals.clear();
      _savedCategoryColors.clear();
      _savedCategoryIconCodes.clear();
    });
    _prepareAndNavigate();
  }

  Widget _buildLoadingCenter(BuildContext context) {
    final username = GuestService.workspaceName?.trim() ?? '';
    final displayName = username.isEmpty ? T.get('guestMode') : username;
    final locale = Localizations.localeOf(context).toString();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 3),
        ScrambleText(
          T.get('balance'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 8, color: Colors.grey),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            _finalBalance == null
                ? '--'
                : NumberFormat.currency(
                    locale: locale,
                    symbol: '\u0e3f',
                    decimalDigits: 2,
                  ).format(_finalBalance! *
                    Curves.easeInOutCubic.transform(_slices.value)),
            maxLines: 1,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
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

class _LoadingTransaction {
  const _LoadingTransaction({
    required this.category,
    required this.amount,
    required this.date,
  });

  final String category;
  final double amount;
  final DateTime date;
}
