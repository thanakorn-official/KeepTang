import '../utils/legacy_icons.dart';
import '../widgets/pattern_background.dart';
import '../widgets/safe_sheet.dart';
import 'add_transaction_sheet.dart';
import 'package:flutter/material.dart';
import '../widgets/state_message.dart';
import '../widgets/content_width.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart' show HapticFeedback, SystemNavigator;
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:photo_manager/photo_manager.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:convert';
import 'dart:io';

import '../models/transaction_model.dart';
import '../main.dart';
import '../services/account_service.dart';
import '../services/balance_fill_service.dart';
import '../services/guest_service.dart';
import '../services/payment_account_store.dart';
import '../services/payment_chart_data.dart';
import '../services/slips/slip_image_store.dart';
import '../services/slips/slip_inbox_service.dart';
import '../services/home_widget_service.dart';
import '../services/noah_sync_service.dart';
import '../widgets/notice_bell.dart';
import '../widgets/widget_launch_listener.dart';
import '../widgets/slip_preview.dart';
import 'slip_import_screen.dart';
import '../services/smart_memory_service.dart';
import '../services/slips/slip_qr.dart';
import '../services/slips/slip_reader_service.dart';
import '../services/slips/slip_ocr_parser.dart';
import '../services/transaction_list_query.dart';
import '../utils/category_style.dart';
import '../utils/app_tokens.dart';
import '../utils/l10n.dart';
import '../utils/readable.dart';
import '../utils/shown_name.dart';
import '../utils/money.dart';
import 'settings_screen.dart';
import '../widgets/scramble_text.dart';
import '../widgets/dashboard_skeleton.dart';
import '../widgets/sheet_widgets.dart';
import '../widgets/account_credit_card.dart';
import '../widgets/coach_tour.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen(
      {super.key, this.initialSnapshot, this.initialPaymentStyles});

  final QuerySnapshot? initialSnapshot;

  /// Account icons and colours already read by the splash screen, so the first
  /// frame of the chart is drawn with the right colours (otherwise it starts
  /// red and changes once the settings load).
  final PaymentStyles? initialPaymentStyles;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with TickerProviderStateMixin {
  static const _sortOrderPreferenceKey = 'dashboard_sort_order';
  static const _groupTypePreferenceKey = 'dashboard_group_type';
  static const _sortOrderOptions = ['newest', 'oldest', 'highest', 'lowest'];
  static const _groupTypeOptions = [
    'daily',
    'weekly',
    'monthly',
    'yearly',
    'none',
  ];

  final ScrollController _dashboardScrollController = ScrollController();
  Timer? _floatingActionsTimer;

  /// Hides the floating buttons while scrolling. It is a notifier so a
  /// scroll tick repaints only the buttons, never the whole dashboard.
  final ValueNotifier<bool> _chromeHidden = ValueNotifier<bool>(false);
  final TextEditingController _searchController = TextEditingController();
  late final Stream<QuerySnapshot> _transactionsStream;
  QuerySnapshot? _cachedSnapshot;
  List<TransactionModel> _cachedParsedTransactions = [];
  List<TransactionModel> _cachedAvailableTransactions = [];
  final Map<String, TransactionModel> _cachedTransactionsById = {};
  String? _cachedPendingDeleteKey;
  List<TransactionModel>? _cachedAccountSource;
  String? _cachedAccountScope;
  List<TransactionModel> _cachedAccountTransactions = [];
  List<TransactionModel>? _cachedVisibleSource;
  String? _cachedVisibleKey;
  List<TransactionModel> _cachedVisibleTransactions = [];
  List<dynamic> _cachedVisibleListItems = [];
  List<TransactionModel> _cachedFilteredScopeTransactions = [];
  // Entries hidden from the dashboard in the same scope as the totals: the
  // pie draws them as their own faded pieces, pulled out of the ring.
  List<TransactionModel> _cachedHiddenScopeTransactions = [];
  List<TransactionModel> _cachedHiddenAccountTransactions = [];

  /// What the income / expense totals cover (the period, or "all").
  String _totalsCaption = '';
  int _selectedPaymentPage = 0;

  /// Horizontal offset of the account overview while the finger drags it.
  final ValueNotifier<double> _overviewDx = ValueNotifier<double>(0);
  late final AnimationController _overviewAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );

  /// Plays whenever what the page shows changes (another account, other
  /// filters, grouping or order): the list fades in and the ring draws itself.
  late final AnimationController _changeAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    value: 1,
  );
  late final Animation<double> _changeFade =
      CurvedAnimation(parent: _changeAnim, curve: Curves.easeOutCubic);
  String? _lastChangeKey;

  /// The ring draws itself round, clockwise from the top of its start, once
  /// the data is in and whenever the page shows something else. New figures
  /// on the same view are morphed by the chart itself.
  late final AnimationController _ringAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  /// The account changed by swiping the overview, which already slides:
  /// the fade is skipped once so the two motions do not stack.
  bool _skipNextChange = false;

  void _playChange() {
    if (MediaQuery.maybeDisableAnimationsOf(context) == true) return;
    _changeAnim.forward(from: 0);
    _ringAnim.forward(from: 0);
  }

  void _playRing() {
    if (MediaQuery.maybeDisableAnimationsOf(context) == true) {
      _ringAnim.value = 1;
    } else {
      _ringAnim.forward(from: 0);
    }
  }

  String? _selectedChartCategory;
  DateTime? _lastBackPress;
  // transferId -> the accounts of its legs, for naming a transfer's slice
  // after the other account.
  Map<String, List<String>> _transferLegs = {};
  List<TransactionModel>? _transferLegsSource;
  String? _focusedCategoryAtPointerDown;

  /// Which side the pie shows, picked by tapping the green (income) or red
  /// (expense) total under it: null = the usual chart, otherwise only that
  /// side's money, by category. Tapping the same total again clears it.
  bool? _pieShowsExpense;

  Color get _incomeColor => Readable.income(Theme.of(context).brightness);
  Color get _expenseColor => Readable.expense(Theme.of(context).brightness);

  // What the first-run tour points at.
  final _tourBalanceKey = GlobalKey();
  final _tourChartKey = GlobalKey();
  final _tourTotalsKey = GlobalKey();
  final _tourFiltersKey = GlobalKey();
  final _tourSlipKey = GlobalKey();
  final _tourAddKey = GlobalKey();
  final _tourSettingsKey = GlobalKey();
  bool _tourQueued = false;
  bool _tourCheckedOnce = false;

  /// Once the page has its data and has settled, the main page's tour runs
  /// (only the first time, or again after Settings asked for it).
  void _queueTour() {
    if (_tourQueued) return;
    _tourQueued = true;
    Future.delayed(const Duration(milliseconds: 1200), () async {
      if (!mounted) return;
      _tourQueued = false;
      if (_chromeHidden.value) return;
      // A tour asked for again from Settings starts at the top, where the
      // parts it points at are.
      final scroll = _dashboardScrollController;
      if (!await CoachTour.isDone('dashboard') &&
          mounted &&
          scroll.hasClients &&
          scroll.offset > 0) {
        await scroll.animateTo(0,
            duration: const Duration(milliseconds: 380),
            curve: Curves.easeOutCubic);
        await Future<void>.delayed(const Duration(milliseconds: 120));
        if (!mounted) return;
      }
      await _showTour();
      // A newer version on GitHub now shows in the bell (NoticeBell), with
      // a red dot, instead of a sheet that opens by itself.
    });
  }

  Future<void> _showTour() {
    return CoachTour.maybeShow(context, id: 'dashboard', steps: [
      CoachStep(
          target: _tourBalanceKey,
          icon: Icons.account_balance_wallet_rounded,
          title: T.get('tourDashBalanceTitle'),
          text: T.get('tourDashBalance')),
      CoachStep(
          target: _tourChartKey,
          icon: Icons.donut_large_rounded,
          title: T.get('tourDashChartTitle'),
          text: T.get('tourDashChart')),
      CoachStep(
          target: _tourTotalsKey,
          icon: Icons.swap_vert_rounded,
          title: T.get('tourDashTotalsTitle'),
          text: T.get('tourDashTotals')),
      CoachStep(
          target: _tourFiltersKey,
          icon: Icons.filter_list_rounded,
          title: T.get('tourDashFiltersTitle'),
          text: T.get('tourDashFilters')),
      if (SlipReaderService.supported)
        CoachStep(
            target: _tourSlipKey,
            icon: Icons.document_scanner_rounded,
            title: T.get('tourDashSlipTitle'),
            text: T.get('tourDashSlip')),
      CoachStep(
          target: _tourAddKey,
          icon: Icons.add_rounded,
          title: T.get('tourDashAddTitle'),
          text: T.get('tourDashAdd')),
      CoachStep(
          target: _tourSettingsKey,
          icon: Icons.settings_rounded,
          title: T.get('tourDashSettingsTitle'),
          text: T.get('tourDashSettings')),
    ]);
  }

  void _togglePieSide(bool expense) {
    HapticFeedback.selectionClick();
    setState(() {
      _pieShowsExpense = _pieShowsExpense == expense ? null : expense;
      _selectedChartCategory = null;
    });
  }

  final Map<String, IconData> _categoryIcons = {
    'อาหาร': Icons.restaurant_rounded,
    'เดินทาง': Icons.directions_car_rounded,
    'ช้อปปิ้ง': Icons.shopping_bag_rounded,
    'บิล/ค่าใช้จ่าย': Icons.receipt_rounded,
    'เงินเดือน/รายรับ': Icons.account_balance_wallet_rounded,
    'ความบันเทิง': Icons.movie_rounded,
    'สุขภาพ/พยาบาล': Icons.medical_services_rounded,
    'ที่อยู่อาศัย': Icons.home_rounded,
    'การศึกษา': Icons.school_rounded,
    'การลงทุน': Icons.trending_up_rounded,
    'อื่นๆ': Icons.category_rounded,
  };

  final Map<String, Color> _categoryColors = {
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

  final Map<String, IconData> _paymentIcons = {
    '\u0e44\u0e21\u0e48\u0e23\u0e30\u0e1a\u0e38': Icons.help_outline_rounded,
  };

  final Map<String, Color> _paymentColors = {
    '\u0e44\u0e21\u0e48\u0e23\u0e30\u0e1a\u0e38': Colors.blueGrey,
  };

  final List<Color> _availableColors = [
    Colors.orange,
    Colors.blue,
    Colors.purple,
    Colors.green,
    Colors.redAccent,
    Colors.teal,
    Colors.pink,
    Colors.amber,
    Colors.cyan,
    Colors.indigo,
    Colors.brown,
    Colors.blueGrey,
  ];

  final List<IconData> _selectableCategoryIcons = [
    Icons.restaurant_rounded,
    Icons.directions_car_rounded,
    Icons.shopping_bag_rounded,
    Icons.receipt_rounded,
    Icons.account_balance_wallet_rounded,
    Icons.movie_rounded,
    Icons.medical_services_rounded,
    Icons.home_rounded,
    Icons.school_rounded,
    Icons.trending_up_rounded,
    Icons.pets_rounded,
    Icons.fitness_center_rounded,
    Icons.flight_rounded,
    Icons.sports_esports_rounded,
    Icons.phone_android_rounded,
    Icons.build_rounded,
    Icons.card_giftcard_rounded,
    Icons.category_rounded,
  ];

  final List<IconData> _selectablePaymentIcons = [
    Icons.payments_rounded,
    Icons.account_balance_wallet_rounded,
    Icons.account_balance_wallet_rounded,
    Icons.wallet_rounded,
    Icons.credit_card_rounded,
    Icons.account_balance_rounded,
    Icons.qr_code_scanner_rounded,
    Icons.contactless_rounded,
    Icons.currency_exchange_rounded,
    Icons.monetization_on_rounded,
    Icons.card_membership_rounded,
    Icons.store_rounded,
  ];

  final Set<String> _pendingDeleteIds = {};
  final Set<String> _committedDeleteIds = {};
  final Set<String> _failedDeleteIds = {};
  final Set<String> _finalizingDeleteIds = {};
  TransactionModel? _undoTransaction;
  Timer? _undoTimer;
  final Set<String> _selectedTransactionIds = {};
  List<SlipInboxDraft> _slipDrafts = [];
  bool _isSlipInboxOpen = false;

  final CollectionReference _transactionsCollection =
      GuestService.activeDocument.collection('transactions');

  final _slipInbox = SlipInboxService(GuestService.workspaceScope);

  /// Keeps each account's carried-balance entry right after any change
  /// (an entry added, edited, moved or deleted before the typed balance),
  /// so this page and "My accounts" always show the same balance.
  Timer? _fillTimer;
  bool _fillRunning = false;
  bool _fillAgain = false;

  void _scheduleFillReconcile() {
    _fillTimer?.cancel();
    _fillTimer = Timer(const Duration(milliseconds: 350), _reconcileFills);
  }

  Future<void> _reconcileFills() async {
    if (!mounted) return;
    if (_fillRunning) {
      _fillAgain = true;
      return;
    }
    _fillRunning = true;
    try {
      final accounts = await PaymentAccountStore.load();
      if (accounts.isNotEmpty && mounted) {
        // What the page shows (an entry waiting out its undo is already
        // gone), so the balance never jumps while the undo bar is up.
        await BalanceFillService.reconcile(
            accounts, List.of(_cachedAvailableTransactions));
      }
    } catch (error) {
      debugPrint('Could not bring account balances up to date: $error');
    } finally {
      _fillRunning = false;
    }
    if (_fillAgain && mounted) {
      _fillAgain = false;
      _scheduleFillReconcile();
    }
  }

  String _groupType = 'monthly';
  String _sortOrder = 'newest';
  String _searchQuery = '';
  bool _sortOrderWasChanged = false;
  bool _groupTypeWasChanged = false;

  Set<String> _selectedTypes = {'income', 'expense', 'transfer'};
  Set<String> _selectedCategories = {};
  Set<String> _selectedPayments = {};
  bool _categoryFilterActive = false;
  bool _paymentFilterActive = false;

  /// This page's right to update the home-screen widget, until sign-out.
  final int _widgetSession = HomeWidgetService.openSession();

  @override
  void initState() {
    super.initState();
    _dashboardScrollController.addListener(_handleDashboardScroll);
    _transactionsStream =
        _transactionsCollection.orderBy('date', descending: true).snapshots();
    final styles = widget.initialPaymentStyles;
    if (styles != null) {
      _paymentIcons
        ..clear()
        ..addAll(styles.icons);
      _paymentColors
        ..clear()
        ..addAll(styles.colors);
    }
    _loadCustomSettings();
  }

  @override
  void dispose() {
    _floatingActionsTimer?.cancel();
    _undoTimer?.cancel();
    _fillTimer?.cancel();
    _dashboardScrollController.removeListener(_handleDashboardScroll);
    _dashboardScrollController.dispose();
    _chromeHidden.dispose();
    _overviewAnim.dispose();
    _changeAnim.dispose();
    _ringAnim.dispose();
    _overviewDx.dispose();
    _searchController.dispose();
    super.dispose();
  }

  /// Scrolling down hides the top bar and floating buttons; they return the
  /// moment the page stops, and always while the page moves up.
  void _handleDashboardScroll() {
    final position = _dashboardScrollController.position;
    final direction = position.userScrollDirection;
    if (direction == ScrollDirection.forward ||
        _selectedTransactionIds.isNotEmpty) {
      _chromeHidden.value = false;
    } else if (direction == ScrollDirection.reverse && position.pixels > 8) {
      _chromeHidden.value = true;
    }
    _floatingActionsTimer?.cancel();
    _floatingActionsTimer = Timer(const Duration(milliseconds: 120), () {
      if (!mounted) return;
      _chromeHidden.value = false;
    });
  }

  Future<int?> _scanRecentSlips({required bool Function() isActive}) async {
    final assets = await PhotoManager.getAssetListPaged(
      page: 0,
      pageCount: 24,
      type: RequestType.image,
      filterOption: FilterOptionGroup(
        orders: const [
          OrderOption(type: OrderOptionType.createDate, asc: false),
        ],
      ),
    );
    if (!isActive()) return null;
    if (assets.isEmpty) return 0;

    final processedIds = await _slipInbox.loadProcessedAssetIds();
    final pendingIds =
        _slipDrafts.map((draft) => draft.assetId).whereType<String>().toSet();

    var addedCount = 0;
    final recognizer = TextRecognizer();
    try {
      for (final asset in assets) {
        if (!isActive()) return null;
        if (processedIds.contains(asset.id) || pendingIds.contains(asset.id)) {
          continue;
        }

        final File image;
        final SlipOcrResult latinResult;
        final SlipQr? qr;
        try {
          final file = await asset.file;
          if (!isActive()) return null;
          if (file == null) continue;
          image = file;
          qr = await SlipReaderService.readQr(file.path);
          latinResult = SlipOcrParser.parse(
            await _recognizeText(recognizer, file.path),
          );
        } catch (error) {
          debugPrint('Could not read a recent gallery image: $error');
          continue;
        }
        if (!isActive()) return null;
        final SlipOcrResult result;
        if (qr != null) {
          // The slip's QR code proves it is a slip, however the text read.
          result = qr
              .applyTo(await _enrichSlipWithThaiText(latinResult, image.path));
        } else if (latinResult.looksLikeTransferSlip) {
          result = await _enrichSlipWithThaiText(latinResult, image.path);
        } else if (latinResult.amount != null &&
            (latinResult.hasSlipHint ||
                latinResult.date != null ||
                latinResult.referenceNumber != null)) {
          final thai = await _readThaiSlip(image.path);
          if (thai == null || !thai.looksLikeTransferSlip) continue;
          result = SlipOcrParser.merge(thai, latinResult);
        } else {
          continue;
        }
        if (!isActive()) return null;

        final imageBytes = await image.readAsBytes();
        final duplicateIndex = await _findQueuedImage(imageBytes);
        if (!isActive()) return null;
        if (duplicateIndex != null) {
          final existing = _slipDrafts[duplicateIndex];
          _slipDrafts[duplicateIndex] = existing.copyWith(
            assetId: asset.id,
            title: existing.title.trim().isEmpty ? result.title : null,
            transactionNo: (existing.referenceNumber ?? '').trim().isEmpty
                ? result.referenceNumber
                : null,
          );
        } else {
          final draft = await SlipInboxService.storeDraft(
            imageBytes: imageBytes,
            extension: _imageExtension(image.path),
            title: result.title ?? '',
            amount: result.amount,
            date: _dateTimeFromSlip(result, asset.createDateTime),
            category: _slipDraftCategory,
            paymentMethod: _paymentIcons.keys.first,
            isExpense: true,
            transactionNo: result.referenceNumber,
            assetId: asset.id,
          );
          if (!isActive()) {
            await File(draft.imagePath).delete();
            return null;
          }
          _slipDrafts = [..._slipDrafts, draft.copyWith(selected: false)];
          addedCount++;
        }
        pendingIds.add(asset.id);
        await _slipInbox.saveDrafts(_slipDrafts);
      }
    } finally {
      await recognizer.close();
    }

    return addedCount;
  }

  Future<String> _recognizeText(
    TextRecognizer recognizer,
    String imagePath,
  ) async {
    final recognized = await recognizer.processImage(
      InputImage.fromFilePath(imagePath),
    );
    return recognized.text;
  }

  String _imageExtension(String path) {
    final name = path.split(Platform.pathSeparator).last;
    final dotIndex = name.lastIndexOf('.');
    return dotIndex < 0 ? 'jpg' : name.substring(dotIndex + 1);
  }

  Future<int?> _findQueuedImage(List<int> imageBytes) async {
    for (var index = 0; index < _slipDrafts.length; index++) {
      final file = File(_slipDrafts[index].imagePath);
      if (!await file.exists()) continue;
      if (await file.length() != imageBytes.length) continue;
      final queuedBytes = await file.readAsBytes();
      if (listEquals(queuedBytes, imageBytes)) return index;
    }
    return null;
  }

  void _showSlipInboxError() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: ScrambleText(T.get('slipInboxFailed'))),
    );
  }

  Future<void> _showSlipImagePreview(
    BuildContext context,
    String imagePath,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.all(12),
        child: SizedBox(
          width: double.maxFinite,
          height: MediaQuery.sizeOf(dialogContext).height * 0.82,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.pop(dialogContext),
            child: InteractiveViewer(
              minScale: 1,
              maxScale: 4,
              child: Image.file(
                File(imagePath),
                width: double.infinity,
                height: double.infinity,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const Center(
                  child: Icon(Icons.broken_image_rounded, size: 48),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Slips are filed under "unspecified" until the user picks a category.
  String get _slipDraftCategory => _categoryIcons.containsKey('ไม่ระบุ')
      ? 'ไม่ระบุ'
      : _categoryIcons.keys.first;

  /// The slip page: pick, check and save slips in three big steps, with
  /// the reading progress shown step by step. Slips still waiting in the
  /// older inbox are one tap away from there.
  /// A home-screen widget opened the app: show the account it is set to.
  void _onWidgetAccount(String account) {
    // Back to the main page first, closing whatever is open over it.
    final page = ModalRoute.of(context);
    if (page != null && !page.isCurrent) {
      Navigator.of(context).popUntil((route) => route == page);
    }
    final list = _paymentIcons.keys.toList();
    // An account renamed or removed since then: all accounts.
    final index =
        account == HomeWidgetService.allId ? 0 : list.indexOf(account) + 1;
    _selectPaymentAccount(index,
        slideDirection: index >= _selectedPaymentPage ? 1 : -1);
  }

  Future<void> _openSlipPage() async {
    var pending = 0;
    try {
      pending = (await _slipInbox.loadDrafts()).length;
    } catch (_) {}
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (pageContext) => SlipImportScreen(
        showAutoScan: true,
        pendingInbox: pending,
        onOpenInbox: () {
          Navigator.of(pageContext).pop();
          _showSlipInboxSheet();
        },
      ),
    ));
    if (mounted) await _loadCustomSettings();
  }

  Future<void> _showSlipInboxSheet() async {
    if (!mounted || _isSlipInboxOpen) return;
    _isSlipInboxOpen = true;
    var isProcessing = false;
    var processingMessage = '';
    String? scanStatus;

    try {
      _slipDrafts = await _slipInbox.loadDrafts();
      if (!mounted) return;
      await showSafeSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (sheetContext) => StatefulBuilder(
          builder: (context, setSheetState) {
            final canScanSlips = _supportsSlipOcr;

            Future<void> scanRecentImages() async {
              if (isProcessing) return;
              bool isActive() =>
                  mounted &&
                  sheetContext.mounted &&
                  ModalRoute.of(sheetContext)?.isCurrent == true;

              setSheetState(() {
                isProcessing = true;
                processingMessage = T.get('slipGalleryScanning');
                scanStatus = null;
              });
              try {
                const permissionRequest = PermissionRequestOption(
                  androidPermission: AndroidPermission(
                    type: RequestType.image,
                    mediaLocation: false,
                  ),
                );
                final permission = await PhotoManager.requestPermissionExtend(
                  requestOption: permissionRequest,
                );
                if (!isActive()) return;
                if (!permission.hasAccess) {
                  scanStatus = T.get('slipPhotoPermissionDenied');
                  return;
                }

                final count = await _scanRecentSlips(isActive: isActive);
                if (count == null || !isActive()) return;
                scanStatus = count == 0
                    ? T.get('slipGalleryNoNewSlips')
                    : T.get('slipOcrReview');
              } catch (error) {
                debugPrint('Could not scan recent gallery images: $error');
                scanStatus = T.get('slipInboxFailed');
              } finally {
                if (sheetContext.mounted) {
                  setSheetState(() => isProcessing = false);
                }
              }
            }

            Future<void> importImage(
              XFile image, {
              bool keepProcessing = false,
            }) async {
              setSheetState(() {
                isProcessing = true;
                processingMessage = T.get('slipOcrProcessing');
                scanStatus = null;
              });
              try {
                final result = await _readSlipImage(image);
                final bytes = await image.readAsBytes();
                final draft = await SlipInboxService.storeDraft(
                  imageBytes: bytes,
                  extension: _imageExtension(image.path),
                  title: result.title ?? '',
                  amount: result.amount,
                  date: _dateTimeFromSlip(result, DateTime.now()),
                  category: _slipDraftCategory,
                  paymentMethod: _paymentIcons.keys.first,
                  isExpense: true,
                  transactionNo: result.referenceNumber,
                );
                final updatedDrafts = [..._slipDrafts, draft];
                await _slipInbox.saveDrafts(updatedDrafts);
                if (!sheetContext.mounted) return;
                setState(() => _slipDrafts = updatedDrafts);
                setSheetState(() {
                  isProcessing = keepProcessing;
                  scanStatus = _slipReviewMessage(result);
                });
              } catch (error) {
                debugPrint('Could not import slip image: $error');
                if (!sheetContext.mounted) return;
                setSheetState(() {
                  isProcessing = keepProcessing;
                  scanStatus = T.get('slipOcrFailed');
                });
              }
            }

            Future<void> chooseGalleryImages() async {
              try {
                setSheetState(() {
                  isProcessing = true;
                  processingMessage = T.get('slipOcrProcessing');
                });
                final images = await ImagePicker().pickMultiImage(
                  imageQuality: 100,
                );
                if (!sheetContext.mounted) return;
                for (final image in images) {
                  if (!sheetContext.mounted) break;
                  await importImage(image, keepProcessing: true);
                }
                if (sheetContext.mounted) {
                  setSheetState(() => isProcessing = false);
                }
              } catch (error) {
                debugPrint('Could not select slip images: $error');
                if (sheetContext.mounted) {
                  setSheetState(() => isProcessing = false);
                  ScaffoldMessenger.of(sheetContext).showSnackBar(
                    SnackBar(content: ScrambleText(T.get('slipInboxFailed'))),
                  );
                }
              }
            }

            Future<void> takeSlipPhoto() async {
              try {
                final image = await ImagePicker().pickImage(
                  source: ImageSource.camera,
                  imageQuality: 100,
                );
                if (image != null && sheetContext.mounted) {
                  await importImage(image);
                }
              } catch (error) {
                debugPrint('Could not take slip photo: $error');
                if (sheetContext.mounted) {
                  ScaffoldMessenger.of(sheetContext).showSnackBar(
                    SnackBar(content: ScrambleText(T.get('slipInboxFailed'))),
                  );
                }
              }
            }

            Future<void> editDraft(SlipInboxDraft draft) async {
              var title = draft.title;
              var amountText = draft.amount?.toStringAsFixed(2) ?? '';
              final referenceField = GlobalKey<FormFieldState<String>>();
              var date = draft.date;
              var category = _categoryIcons.containsKey(draft.category)
                  ? draft.category
                  : _categoryIcons.keys.first;
              var paymentMethod = _paymentIcons.containsKey(draft.paymentMethod)
                  ? draft.paymentMethod
                  : _paymentIcons.keys.first;
              var isExpense = draft.isExpense;
              try {
                final edited = await showSafeSheet<SlipInboxDraft>(
                  context: sheetContext,
                  isScrollControlled: true,
                  showDragHandle: true,
                  builder: (dialogContext) => StatefulBuilder(
                    builder: (context, setDialogState) {
                      final kindColor = isExpense ? Colors.red : Colors.green;
                      return Padding(
                        padding: EdgeInsets.fromLTRB(20, 0, 20,
                            12 + MediaQuery.viewInsetsOf(context).bottom),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Flexible(
                              child: SingleChildScrollView(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(T.get('edit'),
                                        style: const TextStyle(
                                            fontSize: 22,
                                            fontWeight: FontWeight.w800)),
                                    const SizedBox(height: 14),
                                    SegmentedButton<bool>(
                                      showSelectedIcon: false,
                                      segments: [
                                        ButtonSegment(
                                            value: true,
                                            label:
                                                ScrambleText(T.get('expense'))),
                                        ButtonSegment(
                                            value: false,
                                            label:
                                                ScrambleText(T.get('income'))),
                                      ],
                                      selected: {isExpense},
                                      onSelectionChanged: (v) => setDialogState(
                                          () => isExpense = v.first),
                                    ),
                                    const SizedBox(height: 12),
                                    Container(
                                      padding: const EdgeInsets.fromLTRB(
                                          16, 12, 16, 8),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(22),
                                        gradient: LinearGradient(
                                          colors: [
                                            kindColor.withValues(alpha: .16),
                                            kindColor.withValues(alpha: .05)
                                          ],
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                        ),
                                        border: Border.all(
                                            color: kindColor.withValues(
                                                alpha: .35)),
                                      ),
                                      child: Column(children: [
                                        Text(T.get('amountLabel'),
                                            style: TextStyle(
                                                color: kindColor,
                                                fontWeight: FontWeight.w700,
                                                fontSize: 13)),
                                        MediaQuery.withClampedTextScaling(
                                          maxScaleFactor: 1.15,
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Text(Money.symbol,
                                                  style: TextStyle(
                                                      fontSize: 30,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      color: kindColor)),
                                              const SizedBox(width: 6),
                                              Flexible(
                                                child: IntrinsicWidth(
                                                  child: ConstrainedBox(
                                                    constraints:
                                                        const BoxConstraints(
                                                            minWidth: 90),
                                                    child: TextFormField(
                                                      initialValue: amountText,
                                                      onChanged: (value) =>
                                                          amountText = value,
                                                      textAlign:
                                                          TextAlign.center,
                                                      keyboardType:
                                                          const TextInputType
                                                              .numberWithOptions(
                                                              decimal: true),
                                                      style: TextStyle(
                                                          fontSize: 38,
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          color: kindColor),
                                                      decoration:
                                                          InputDecoration(
                                                        hintText: '0.00',
                                                        hintStyle: TextStyle(
                                                            color: kindColor
                                                                .withValues(
                                                                    alpha: .3)),
                                                        filled: false,
                                                        border:
                                                            InputBorder.none,
                                                        enabledBorder:
                                                            InputBorder.none,
                                                        focusedBorder:
                                                            InputBorder.none,
                                                        isDense: true,
                                                        contentPadding:
                                                            EdgeInsets.zero,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ]),
                                    ),
                                    const SizedBox(height: 14),
                                    TextFormField(
                                      initialValue: title,
                                      onChanged: (value) => title = value,
                                      decoration: InputDecoration(
                                        labelText: T.get('titleLabel'),
                                        prefixIcon:
                                            const Icon(Icons.edit_rounded),
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    _buildDateTimeControls(
                                      pickerContext: context,
                                      value: date,
                                      onChanged: (value) =>
                                          setDialogState(() => date = value),
                                    ),
                                    DropdownButtonFormField<String>(
                                      initialValue: category,
                                      isExpanded: true,
                                      decoration: InputDecoration(
                                        labelText: T.get('categoryLabel'),
                                      ),
                                      items: _categoryIcons.keys.map((item) {
                                        return DropdownMenuItem(
                                          value: item,
                                          child: Row(
                                            children: [
                                              Icon(
                                                _iconOf(item),
                                                color: _colorOf(item),
                                                size: 19,
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  item,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      }).toList(),
                                      onChanged: (value) {
                                        if (value != null) {
                                          setDialogState(
                                              () => category = value);
                                        }
                                      },
                                    ),
                                    const SizedBox(height: 12),
                                    DropdownButtonFormField<String>(
                                      initialValue: paymentMethod,
                                      isExpanded: true,
                                      decoration: InputDecoration(
                                        labelText: T.get('paymentMethodLabel'),
                                      ),
                                      items: _paymentIcons.keys.map((item) {
                                        return DropdownMenuItem(
                                          value: item,
                                          child: Row(
                                            children: [
                                              Icon(
                                                _paymentIconOf(item),
                                                color: _paymentColorOf(item),
                                                size: 19,
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  item,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      }).toList(),
                                      onChanged: (value) {
                                        if (value != null) {
                                          setDialogState(
                                              () => paymentMethod = value);
                                        }
                                      },
                                    ),
                                    const SizedBox(height: 12),
                                    _buildReferenceNumberField(
                                      referenceField,
                                      initialValue: draft.referenceNumber ?? '',
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            // Always visible, however long the form is.
                            const SizedBox(height: 12),
                            Row(children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => Navigator.pop(dialogContext),
                                  child: ScrambleText(T.get('cancel')),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                flex: 2,
                                child: FilledButton(
                                  onPressed: () {
                                    final amount = double.tryParse(
                                      amountText.replaceAll(',', '').trim(),
                                    );
                                    if (amount == null ||
                                        !amount.isFinite ||
                                        amount <= 0 ||
                                        amount > 1000000000) {
                                      ScaffoldMessenger.of(dialogContext)
                                          .showSnackBar(
                                        SnackBar(
                                          content: ScrambleText(
                                              T.get('slipInboxIncomplete')),
                                        ),
                                      );
                                      return;
                                    }
                                    Navigator.pop(
                                      dialogContext,
                                      draft.copyWith(
                                        title: title.trim(),
                                        amount: amount,
                                        date: date,
                                        category: category,
                                        paymentMethod: paymentMethod,
                                        isExpense: isExpense,
                                        transactionNo: referenceField
                                                .currentState?.value
                                                ?.trim() ??
                                            '',
                                      ),
                                    );
                                  },
                                  child: ScrambleText(T.get('save')),
                                ),
                              ),
                            ]),
                          ],
                        ),
                      );
                    },
                  ),
                );
                if (edited == null || !sheetContext.mounted) return;
                final updatedDrafts = _slipDrafts
                    .map((item) => item.id == draft.id ? edited : item)
                    .toList();
                await _slipInbox.saveDrafts(updatedDrafts);
                if (sheetContext.mounted) {
                  setState(() => _slipDrafts = updatedDrafts);
                  setSheetState(() {});
                }
              } catch (error) {
                debugPrint('Could not edit slip draft: $error');
                if (sheetContext.mounted) {
                  ScaffoldMessenger.of(sheetContext).showSnackBar(
                    SnackBar(content: ScrambleText(T.get('saveError'))),
                  );
                }
              }
            }

            Future<void> deleteDraft(SlipInboxDraft draft) async {
              try {
                await _slipInbox.removeDrafts(
                  _slipDrafts,
                  {draft.id},
                );
                if (!sheetContext.mounted) return;
                setState(() {
                  _slipDrafts =
                      _slipDrafts.where((item) => item.id != draft.id).toList();
                });
                setSheetState(() {});
              } catch (error) {
                debugPrint('Could not delete slip draft: $error');
                if (sheetContext.mounted) {
                  ScaffoldMessenger.of(sheetContext).showSnackBar(
                    SnackBar(content: ScrambleText(T.get('saveError'))),
                  );
                }
              }
            }

            Future<void> addSelectedDrafts() async {
              final selected = _slipDrafts
                  .where((draft) => draft.selected)
                  .toList(growable: false);
              if (selected.isEmpty) return;
              if (selected.any((draft) =>
                  draft.amount == null ||
                  !draft.amount!.isFinite ||
                  draft.amount! <= 0 ||
                  draft.amount! > 1000000000)) {
                ScaffoldMessenger.of(sheetContext).showSnackBar(
                  SnackBar(content: ScrambleText(T.get('slipInboxIncomplete'))),
                );
                return;
              }

              setSheetState(() {
                isProcessing = true;
                processingMessage = T.get('slipInboxSaving');
              });
              try {
                for (var start = 0; start < selected.length; start += 450) {
                  final chunk = selected.skip(start).take(450).toList();
                  final batch = FirebaseFirestore.instance.batch();
                  final draftIds = <String>{};
                  for (final draft in chunk) {
                    final reference = _transactionsCollection.doc();
                    // Keep the original slip so the transaction can show it.
                    final slipName =
                        await SlipImageStore.saveFile(draft.imagePath);
                    batch.set(reference, {
                      if (slipName != null) 'slipImage': slipName,
                      if (TransactionModel.isFutureDay(draft.date))
                        'hiddenFromDashboard': true,
                      'title': draft.title.trim().isEmpty
                          ? T.get('slipTransactionTitle')
                          : draft.title.trim(),
                      'amount': draft.amount,
                      'date': draft.date.toIso8601String(),
                      'isExpense': draft.isExpense ? 1 : 0,
                      'category': draft.category,
                      'paymentMethod': draft.paymentMethod,
                      ...TransactionModel.referenceFields(
                        draft.referenceNumber ?? '',
                      ),
                    });
                    draftIds.add(draft.id);
                  }
                  await batch.commit();
                  await _slipInbox.removeDrafts(_slipDrafts, draftIds);
                  _slipDrafts = _slipDrafts
                      .where((draft) => !draftIds.contains(draft.id))
                      .toList();
                  if (sheetContext.mounted) {
                    setState(() {});
                    setSheetState(() {});
                  }
                }
                if (sheetContext.mounted && _slipDrafts.isEmpty) {
                  Navigator.pop(sheetContext);
                }
              } catch (error) {
                debugPrint('Could not save selected slips: $error');
                if (sheetContext.mounted) {
                  ScaffoldMessenger.of(sheetContext).showSnackBar(
                    SnackBar(content: ScrambleText(T.get('saveError'))),
                  );
                }
              } finally {
                if (sheetContext.mounted) {
                  setSheetState(() => isProcessing = false);
                }
              }
            }

            final selectedCount =
                _slipDrafts.where((draft) => draft.selected).length;

            Future<void> setAllSelected(bool value) async {
              final updated = [
                for (final d in _slipDrafts) d.copyWith(selected: value)
              ];
              try {
                await _slipInbox.saveDrafts(updated);
                if (sheetContext.mounted) {
                  setState(() => _slipDrafts = updated);
                  setSheetState(() {});
                }
              } catch (error) {
                debugPrint('Could not update slip selection: $error');
              }
            }

            return SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) => SizedBox(
                  height: constraints.maxHeight * 0.9,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Column(
                      children: [
                        Row(children: [
                          Expanded(
                            child: ScrambleText(
                              T.get('slipInboxTitle'),
                              style: const TextStyle(
                                  fontSize: 22, fontWeight: FontWeight.w800),
                            ),
                          ),
                          if (_slipDrafts.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .primary
                                    .withValues(alpha: .14),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text('${_slipDrafts.length}',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary)),
                            ),
                        ]),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.tonalIcon(
                                onPressed: isProcessing || !canScanSlips
                                    ? null
                                    : chooseGalleryImages,
                                icon: const Icon(Icons.photo_library_rounded),
                                label: ScrambleText(
                                    T.get('chooseMultipleSlips'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton.filledTonal(
                              tooltip: T.get('takeSlipPhoto'),
                              onPressed: isProcessing || !canScanSlips
                                  ? null
                                  : takeSlipPhoto,
                              icon: const Icon(Icons.photo_camera_rounded),
                            ),
                            if (canScanSlips) ...[
                              const SizedBox(width: 6),
                              IconButton.filledTonal(
                                tooltip: T.get('slipGalleryScanRecent'),
                                onPressed:
                                    isProcessing ? null : scanRecentImages,
                                icon: const Icon(Icons.manage_search_rounded),
                              ),
                            ],
                            if (_slipDrafts.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              // One button: select everything, or clear.
                              IconButton.filledTonal(
                                tooltip: selectedCount == _slipDrafts.length
                                    ? T.get('obClearSelection')
                                    : T.get('obSelectAll'),
                                onPressed: isProcessing
                                    ? null
                                    : () => setAllSelected(
                                        selectedCount != _slipDrafts.length),
                                icon: Icon(selectedCount == _slipDrafts.length
                                    ? Icons.deselect_rounded
                                    : Icons.done_all_rounded),
                              ),
                            ],
                          ],
                        ),
                        if (isProcessing) ...[
                          const LinearProgressIndicator(),
                          const SizedBox(height: 6),
                          Text(processingMessage),
                        ] else if (scanStatus != null)
                          Text(scanStatus!, textAlign: TextAlign.center),
                        if (!canScanSlips)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: ScrambleText(T.get('slipOcrUnsupported')),
                          ),
                        if (_slipDrafts.isEmpty && !isProcessing)
                          Expanded(
                            child: Center(
                                child: ScrambleText(T.get('slipInboxEmpty'))),
                          )
                        else
                          Expanded(
                            child: ListView.builder(
                              itemCount: _slipDrafts.length,
                              itemBuilder: (context, index) {
                                final draft = _slipDrafts[index];
                                final datePattern = draft.date.second == 0
                                    ? 'dd/MM/yyyy HH:mm'
                                    : 'dd/MM/yyyy HH:mm:ss';
                                final formattedDate = DateFormat(
                                  datePattern,
                                  languageNotifier.value,
                                ).format(draft.date);
                                final scheme = Theme.of(context).colorScheme;
                                Future<void> toggle(bool? value) async {
                                  final updatedDrafts = [..._slipDrafts];
                                  updatedDrafts[index] = draft.copyWith(
                                    selected: value ?? false,
                                  );
                                  try {
                                    await _slipInbox.saveDrafts(updatedDrafts);
                                    if (sheetContext.mounted) {
                                      setState(
                                          () => _slipDrafts = updatedDrafts);
                                      setSheetState(() {});
                                    }
                                  } catch (error) {
                                    debugPrint(
                                      'Could not update slip selection: $error',
                                    );
                                    if (sheetContext.mounted) {
                                      ScaffoldMessenger.of(sheetContext)
                                          .showSnackBar(
                                        SnackBar(
                                          content:
                                              ScrambleText(T.get('saveError')),
                                        ),
                                      );
                                    }
                                  }
                                }

                                return Card(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  clipBehavior: Clip.antiAlias,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(18),
                                    side: BorderSide(
                                      color: draft.selected
                                          ? scheme.primary
                                          : scheme.outlineVariant
                                              .withValues(alpha: .5),
                                      width: draft.selected ? 1.6 : 1,
                                    ),
                                  ),
                                  child: InkWell(
                                    onTap: isProcessing
                                        ? null
                                        : () => editDraft(draft),
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                          12, 12, 4, 4),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              GestureDetector(
                                                onTap: isProcessing
                                                    ? null
                                                    : () =>
                                                        _showSlipImagePreview(
                                                          sheetContext,
                                                          draft.imagePath,
                                                        ),
                                                child: ClipRRect(
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                  child: Image.file(
                                                    File(draft.imagePath),
                                                    width: 56,
                                                    height: 68,
                                                    cacheWidth: 168,
                                                    fit: BoxFit.cover,
                                                    errorBuilder:
                                                        (_, __, ___) =>
                                                            const SizedBox(
                                                      width: 56,
                                                      height: 68,
                                                      child: Icon(
                                                        Icons
                                                            .receipt_long_outlined,
                                                        size: 32,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      draft.amount == null
                                                          ? T.get(
                                                              'slipInboxMissingAmount')
                                                          : '${Money.symbol}${NumberFormat('#,##0.00').format(draft.amount)}',
                                                      style: TextStyle(
                                                        fontSize: 20,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        color:
                                                            draft.amount == null
                                                                ? scheme.error
                                                                : null,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 3),
                                                    Row(children: [
                                                      Icon(
                                                          Icons
                                                              .schedule_rounded,
                                                          size: 14,
                                                          color: scheme
                                                              .onSurfaceVariant),
                                                      const SizedBox(width: 4),
                                                      Flexible(
                                                        child: Text(
                                                          formattedDate,
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: TextStyle(
                                                              fontSize: 12.5,
                                                              color: scheme
                                                                  .onSurfaceVariant),
                                                        ),
                                                      ),
                                                    ]),
                                                    const SizedBox(height: 3),
                                                    Text(
                                                      draft.title.trim().isEmpty
                                                          ? T.get(
                                                              'slipTransactionTitle')
                                                          : draft.title,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                          fontSize: 13.5,
                                                          fontWeight:
                                                              FontWeight.w600),
                                                    ),
                                                    if (draft.referenceNumber
                                                            ?.isNotEmpty ==
                                                        true)
                                                      Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .only(top: 3),
                                                        child: Text(
                                                          '${T.get('transactionReferenceShort')} ${draft.referenceNumber}',
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: TextStyle(
                                                              fontSize: 12,
                                                              color: scheme
                                                                  .onSurfaceVariant),
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                              ),
                                              // Checkbox and the card's actions sit together
                                              // inside the card: no separate text row.
                                              Column(
                                                children: [
                                                  Checkbox(
                                                    value: draft.selected,
                                                    onChanged: isProcessing
                                                        ? null
                                                        : toggle,
                                                  ),
                                                  PopupMenuButton<String>(
                                                    tooltip: T.get('edit'),
                                                    enabled: !isProcessing,
                                                    icon: const Icon(Icons
                                                        .more_horiz_rounded),
                                                    onSelected: (value) {
                                                      if (value == 'edit') {
                                                        editDraft(draft);
                                                      } else {
                                                        deleteDraft(draft);
                                                      }
                                                    },
                                                    itemBuilder: (_) => [
                                                      PopupMenuItem(
                                                        value: 'edit',
                                                        child: Row(children: [
                                                          const Icon(
                                                              Icons
                                                                  .edit_outlined,
                                                              size: 20),
                                                          const SizedBox(
                                                              width: 10),
                                                          Text(T.get('edit')),
                                                        ]),
                                                      ),
                                                      PopupMenuItem(
                                                        value: 'delete',
                                                        child: Row(children: [
                                                          const Icon(
                                                              Icons
                                                                  .delete_outline,
                                                              size: 20,
                                                              color:
                                                                  Colors.red),
                                                          const SizedBox(
                                                              width: 10),
                                                          Text(T.get('delete')),
                                                        ]),
                                                      ),
                                                    ],
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: isProcessing || selectedCount == 0
                                ? null
                                : addSelectedDrafts,
                            icon: const Icon(Icons.playlist_add_check_rounded),
                            label: Text(
                              '${T.get('addSelectedSlips')} ($selectedCount)',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      );
    } catch (error) {
      debugPrint('Could not open slip inbox: $error');
      _showSlipInboxError();
    } finally {
      _isSlipInboxOpen = false;
    }
  }

  void _selectPaymentAccount(int index,
      {int slideDirection = 1, bool resetScroll = true}) {
    final payments = _paymentIcons.keys.toList();
    final targetIndex = index.clamp(0, payments.length).toInt();
    if (targetIndex == _selectedPaymentPage) return;

    setState(() {
      _selectedPaymentPage = targetIndex;
      _selectedChartCategory = null;
      _selectedTransactionIds.clear();
    });
    if (!resetScroll) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_dashboardScrollController.hasClients) {
        _dashboardScrollController.jumpTo(0);
      }
    });
  }

  /// The overview moves exactly with the finger; letting go past a quarter
  /// of the width (or with a flick) slides it out and the next account in.
  void _overviewDragUpdate(DragUpdateDetails details, double width) {
    _overviewAnim.stop();
    final last = _paymentIcons.length;
    final dx = details.delta.dx;
    final pullingPastEdge =
        (_selectedPaymentPage <= 0 && _overviewDx.value + dx > 0) ||
            (_selectedPaymentPage >= last && _overviewDx.value + dx < 0);
    _overviewDx.value = (_overviewDx.value + (pullingPastEdge ? dx * .35 : dx))
        .clamp(-width, width);
  }

  Future<void> _overviewDragEnd(DragEndDetails details, double width) async {
    final dx = _overviewDx.value;
    final velocity = details.primaryVelocity ?? 0;
    // A flick only counts once the finger has really travelled sideways, so
    // a fast, slightly slanted scroll down the page never changes account.
    final direction =
        (dx < -width * .25 || (velocity < -700 && dx < -width * .12))
            ? 1
            : (dx > width * .25 || (velocity > 700 && dx > width * .12))
                ? -1
                : 0;
    final target = _selectedPaymentPage + direction;
    if (direction == 0 || target < 0 || target > _paymentIcons.length) {
      await _animateOverviewTo(0);
      return;
    }
    await _animateOverviewTo(-direction * width);
    if (!mounted) return;
    _skipNextChange = true;
    _selectPaymentAccount(target,
        slideDirection: direction, resetScroll: false);
    _overviewDx.value = direction * width;
    await _animateOverviewTo(0);
  }

  Future<void> _animateOverviewTo(double to) async {
    final from = _overviewDx.value;
    if (from == to) return;
    final curve =
        CurvedAnimation(parent: _overviewAnim, curve: Curves.easeOutCubic);
    void tick() => _overviewDx.value = from + (to - from) * curve.value;
    curve.addListener(tick);
    try {
      await _overviewAnim.forward(from: 0).orCancel;
    } on TickerCanceled {
      // A new drag took over.
    } finally {
      curve.removeListener(tick);
      curve.dispose();
    }
  }

  Widget _buildAccountOverview({
    required String? paymentScope,
    required List<TransactionModel> accountTransactions,
    required List<TransactionModel> chartTransactions,
    List<TransactionModel> hiddenChartTransactions = const [],
    List<TransactionModel> hiddenAccountTransactions = const [],
    required double income,
    required double expense,
    required double selectedNet,
  }) {
    final width = MediaQuery.sizeOf(context).width;
    // A tapped total narrows the pie to that side's money, by category.
    final side = _pieShowsExpense;
    final pieTransactions = side == null
        ? chartTransactions
        : chartTransactions.where((tx) => tx.isExpense == side).toList();
    final hiddenPieTransactions = side == null
        ? hiddenChartTransactions
        : hiddenChartTransactions.where((tx) => tx.isExpense == side).toList();
    // The sideways swipe needs twice the usual travel before it claims the
    // finger, so the page's own vertical scroll wins any slanted fling.
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        HorizontalDragGestureRecognizer: GestureRecognizerFactoryWithHandlers<
            HorizontalDragGestureRecognizer>(
          () => HorizontalDragGestureRecognizer(debugOwner: this),
          (recognizer) {
            recognizer
              ..gestureSettings = const DeviceGestureSettings(touchSlop: 36)
              ..onStart = ((_) => _overviewAnim.stop())
              ..onUpdate = ((details) => _overviewDragUpdate(details, width))
              ..onEnd = ((details) => _overviewDragEnd(details, width))
              ..onCancel = (() => _animateOverviewTo(0));
          },
        ),
      },
      child: ValueListenableBuilder<double>(
        valueListenable: _overviewDx,
        builder: (context, dx, child) => Opacity(
          opacity: (1 - .6 * (dx.abs() / width)).clamp(0.0, 1.0),
          child: Transform.translate(offset: Offset(dx, 0), child: child),
        ),
        child: Column(
          key: ValueKey<String>('overview-${paymentScope ?? 'all'}'),
          children: [
            const SizedBox(height: 24),
            _buildPieChart(pieTransactions,
                selectedNet: selectedNet,
                byAccount: paymentScope == null && side == null,
                scopeName: paymentScope,
                showsExpense: side,
                accountTransactions: accountTransactions,
                hiddenTransactions: paymentScope == null && side == null
                    ? hiddenAccountTransactions
                    : hiddenPieTransactions),
            if (accountTransactions.isEmpty)
              StateMessage(
                kind: StateKind.empty,
                compact: true,
                icon: Icons.receipt_long_rounded,
                title: T.get('noData'),
                message: T.get('noDataHint'),
              ),
            _buildSummaryRow(income, expense),
            const Divider(height: 24),
          ],
        ),
      ),
    );
  }

  IconData _getDefaultCategoryIcon(String cat) =>
      CategoryStyle.categoryIcon(cat);

  Color _getDefaultCategoryColor(String cat) =>
      CategoryStyle.categoryColor(cat);

  IconData _getDefaultPaymentIcon(String pay) => CategoryStyle.paymentIcon(pay);

  Color _getDefaultPaymentColor(String pay) => CategoryStyle.paymentColor(pay);

  Future<void> _loadCustomSettings() async {
    final prefs = await SharedPreferences.getInstance();

    final savedSortOrder = prefs.getString(_sortOrderPreferenceKey);
    final savedGroupType = prefs.getString(_groupTypePreferenceKey);
    if ((!_sortOrderWasChanged && _sortOrderOptions.contains(savedSortOrder)) ||
        (!_groupTypeWasChanged && _groupTypeOptions.contains(savedGroupType))) {
      setState(() {
        if (!_sortOrderWasChanged &&
            _sortOrderOptions.contains(savedSortOrder)) {
          _sortOrder = savedSortOrder!;
        }
        if (!_groupTypeWasChanged &&
            _groupTypeOptions.contains(savedGroupType)) {
          _groupType = savedGroupType!;
        }
      });
    }

    final customCats = prefs
        .getString(GuestService.workspacePreferenceKey('app_categories_list'));
    if (customCats != null) {
      final List<dynamic> decoded = jsonDecode(customCats);
      setState(() {
        _categoryIcons.clear();
        _categoryColors.clear();
        for (var item in decoded) {
          final cat = item.toString();
          _categoryIcons[cat] = _getDefaultCategoryIcon(cat);
          _categoryColors[cat] = _getDefaultCategoryColor(cat);
        }
      });
    }

    final catIconsStr = prefs.getString(
        GuestService.workspacePreferenceKey('app_category_icon_codes'));
    if (catIconsStr != null) {
      final Map<String, dynamic> decoded = jsonDecode(catIconsStr);
      decoded.forEach((k, v) {
        if (_categoryIcons.containsKey(k)) {
          _categoryIcons[k] = _selectableCategoryIcons.firstWhere(
            (icon) => icon.codePoint == LegacyIcons.upgrade(v as int),
            orElse: () => _getDefaultCategoryIcon(k),
          );
        }
      });
    }

    final catColorsStr = prefs.getString(
        GuestService.workspacePreferenceKey('app_category_color_values'));
    if (catColorsStr != null) {
      final Map<String, dynamic> decoded = jsonDecode(catColorsStr);
      decoded.forEach((k, v) {
        if (_categoryColors.containsKey(k)) {
          _categoryColors[k] = Color(v as int);
        }
      });
    }

    final customPayments = prefs
        .getString(GuestService.workspacePreferenceKey('app_payments_list'));
    if (customPayments != null) {
      final List<dynamic> decoded = jsonDecode(customPayments);
      setState(() {
        _paymentIcons.clear();
        _paymentColors.clear();
        for (var item in decoded) {
          final pay = item.toString();
          _paymentIcons[pay] = _getDefaultPaymentIcon(pay);
          _paymentColors[pay] = _getDefaultPaymentColor(pay);
        }
      });
    }

    final payIconsStr = prefs.getString(
        GuestService.workspacePreferenceKey('app_payment_icon_codes'));
    if (payIconsStr != null) {
      final Map<String, dynamic> decoded = jsonDecode(payIconsStr);
      decoded.forEach((k, v) {
        if (_paymentIcons.containsKey(k)) {
          _paymentIcons[k] = _selectablePaymentIcons.firstWhere(
            (icon) => icon.codePoint == LegacyIcons.upgrade(v as int),
            orElse: () => _getDefaultPaymentIcon(k),
          );
        }
      });
    }

    final payColorsStr = prefs.getString(
        GuestService.workspacePreferenceKey('app_payment_color_values'));
    if (payColorsStr != null) {
      final Map<String, dynamic> decoded = jsonDecode(payColorsStr);
      decoded.forEach((k, v) {
        if (_paymentColors.containsKey(k)) {
          _paymentColors[k] = Color(v as int);
        }
      });
    }
    const unspecified = '\u0e44\u0e21\u0e48\u0e23\u0e30\u0e1a\u0e38';
    _categoryIcons.putIfAbsent(unspecified, () => Icons.help_outline_rounded);
    _categoryColors.putIfAbsent(unspecified, () => Colors.blueGrey);
    _paymentIcons.putIfAbsent(unspecified, () => Icons.help_outline_rounded);
    _paymentColors.putIfAbsent(unspecified, () => Colors.blueGrey);
  }

  Future<void> _updateSortOrder(String? value) async {
    if (value == null || !_sortOrderOptions.contains(value)) return;

    setState(() {
      _sortOrder = value;
      _sortOrderWasChanged = true;
    });

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sortOrderPreferenceKey, value);
  }

  Future<void> _updateGroupType(String? value) async {
    if (value == null || !_groupTypeOptions.contains(value)) return;

    setState(() {
      _groupType = value;
      _groupTypeWasChanged = true;
    });

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_groupTypePreferenceKey, value);
  }

  Color _colorOf(String category) {
    if (category == 'transfer') return Colors.blueGrey;
    if (!_categoryColors.containsKey(category)) return Colors.red;
    return _categoryColors[category] ?? Colors.blueGrey;
  }

  IconData _iconOf(String category) {
    if (category == 'transfer') return Icons.swap_horiz_rounded;
    if (!_categoryIcons.containsKey(category)) {
      return Icons.help_outline_rounded;
    }
    return _categoryIcons[category] ?? _getDefaultCategoryIcon(category);
  }

  IconData _paymentIconOf(String payment) {
    if (!_paymentIcons.containsKey(payment)) return Icons.help_outline_rounded;
    return _paymentIcons[payment] ?? _getDefaultPaymentIcon(payment);
  }

  Color _paymentColorOf(String payment) {
    if (!_paymentColors.containsKey(payment)) return Colors.red;
    return _paymentColors[payment] ?? _getDefaultPaymentColor(payment);
  }

  Future<void> _showQuickAddCategoryDialog(
      StateSetter setModalState, ValueChanged<String> onAdded) async {
    final controller = TextEditingController();
    IconData selectedIcon = _selectableCategoryIcons.first;
    Color selectedColor = _availableColors.first;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: ScrambleText(T.get('addCategory')),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: controller,
                    decoration: InputDecoration(
                      labelText: T.get('categoryName'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ScrambleText(T.get('selectIcon'),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _selectableCategoryIcons.map((icon) {
                      final isSelected =
                          selectedIcon.codePoint == icon.codePoint;
                      return GestureDetector(
                        onTap: () => setDialogState(() => selectedIcon = icon),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? Theme.of(context).colorScheme.primaryContainer
                                : Colors.transparent,
                            border: Border.all(
                                color: isSelected
                                    ? Theme.of(context).colorScheme.primary
                                    : Colors.grey.shade300),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(icon,
                              color: isSelected
                                  ? Theme.of(context).colorScheme.primary
                                  : Colors.grey),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  ScrambleText(T.get('pickColor'),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _availableColors.map((color) {
                      final isSelected =
                          selectedColor.toARGB32() == color.toARGB32();
                      return GestureDetector(
                        onTap: () =>
                            setDialogState(() => selectedColor = color),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            border: isSelected
                                ? Border.all(color: Colors.white, width: 3)
                                : null,
                            boxShadow: [
                              if (isSelected)
                                BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.3),
                                    blurRadius: 4,
                                    spreadRadius: 1)
                            ],
                          ),
                          child: isSelected
                              ? const Icon(Icons.check_rounded,
                                  color: Colors.white, size: 18)
                              : null,
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: ScrambleText(T.get('cancel'))),
              ElevatedButton(
                onPressed: () async {
                  final text = controller.text.trim();
                  if (text.isNotEmpty && !_categoryIcons.containsKey(text)) {
                    setState(() {
                      _categoryIcons[text] = selectedIcon;
                      _categoryColors[text] = selectedColor;
                    });
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setString(
                        GuestService.workspacePreferenceKey(
                            'app_categories_list'),
                        jsonEncode(_categoryIcons.keys.toList()));
                    await prefs.setString(
                        GuestService.workspacePreferenceKey(
                            'app_category_icon_codes'),
                        jsonEncode(_categoryIcons
                            .map((k, v) => MapEntry(k, v.codePoint))));
                    await prefs.setString(
                        GuestService.workspacePreferenceKey(
                            'app_category_color_values'),
                        jsonEncode(_categoryColors
                            .map((k, v) => MapEntry(k, v.toARGB32()))));

                    onAdded(text);
                    setModalState(() {});
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: ScrambleText(T.get('save')),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showQuickAddPaymentDialog(
      StateSetter setModalState, ValueChanged<String> onAdded) async {
    final controller = TextEditingController();
    IconData selectedIcon = _selectablePaymentIcons.first;
    Color selectedColor = _availableColors.first;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: ScrambleText(T.get('addPayment')),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: controller,
                    decoration: InputDecoration(
                      labelText: T.get('paymentName'),
                      hintText: T.get('accountNameHint'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ScrambleText(T.get('selectIcon'),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _selectablePaymentIcons.map((icon) {
                      final isSelected =
                          selectedIcon.codePoint == icon.codePoint;
                      return GestureDetector(
                        onTap: () => setDialogState(() => selectedIcon = icon),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? Theme.of(context)
                                    .colorScheme
                                    .secondaryContainer
                                : Colors.transparent,
                            border: Border.all(
                                color: isSelected
                                    ? Theme.of(context).colorScheme.secondary
                                    : Colors.grey.shade300),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(icon,
                              color: isSelected
                                  ? Theme.of(context).colorScheme.secondary
                                  : Colors.grey),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  ScrambleText(T.get('pickColor'),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _availableColors.map((color) {
                      final isSelected =
                          selectedColor.toARGB32() == color.toARGB32();
                      return GestureDetector(
                        onTap: () =>
                            setDialogState(() => selectedColor = color),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            border: isSelected
                                ? Border.all(color: Colors.white, width: 3)
                                : null,
                            boxShadow: [
                              if (isSelected)
                                BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.3),
                                    blurRadius: 4,
                                    spreadRadius: 1)
                            ],
                          ),
                          child: isSelected
                              ? const Icon(Icons.check_rounded,
                                  color: Colors.white, size: 18)
                              : null,
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: ScrambleText(T.get('cancel'))),
              ElevatedButton(
                onPressed: () async {
                  final text = controller.text.trim();
                  if (text.isNotEmpty && !_paymentIcons.containsKey(text)) {
                    setState(() {
                      _paymentIcons[text] = selectedIcon;
                      _paymentColors[text] = selectedColor;
                    });
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setString(
                        GuestService.workspacePreferenceKey(
                            'app_payments_list'),
                        jsonEncode(_paymentIcons.keys.toList()));
                    await prefs.setString(
                        GuestService.workspacePreferenceKey(
                            'app_payment_icon_codes'),
                        jsonEncode(_paymentIcons
                            .map((k, v) => MapEntry(k, v.codePoint))));
                    await prefs.setString(
                        GuestService.workspacePreferenceKey(
                            'app_payment_color_values'),
                        jsonEncode(_paymentColors
                            .map((k, v) => MapEntry(k, v.toARGB32()))));

                    onAdded(text);
                    setModalState(() {});
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: ScrambleText(T.get('save')),
              ),
            ],
          );
        },
      ),
    );
  }

  /// One total under the pie. Tapping it narrows the pie and the list to
  /// that side (income or expense); the chosen total fills in, the other
  /// one fades. Tapping it again shows both.
  Widget _buildSummaryItem(
      String title, double amount, Color color, IconData icon,
      {required bool expense}) {
    final colors = Theme.of(context).colorScheme;
    final selected = _pieShowsExpense == expense;
    final faded = _pieShowsExpense != null && !selected;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 220),
          opacity: faded ? .55 : 1,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              color: Color.alphaBlend(
                  color.withValues(alpha: selected ? .20 : .10),
                  Theme.of(context).cardColor),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                  color: selected ? color : color.withValues(alpha: .22)),
              boxShadow: [
                BoxShadow(
                    color: color.withValues(alpha: selected ? .30 : .16),
                    blurRadius: selected ? 20 : 16,
                    offset: const Offset(0, 6)),
              ],
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => _togglePieSide(expense),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Row(
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color:
                              selected ? color : color.withValues(alpha: .18),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(selected ? Icons.donut_large_rounded : icon,
                            size: 20, color: selected ? Colors.white : color),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w400,
                                    color: selected
                                        ? color
                                        : colors.onSurfaceVariant)),
                            const SizedBox(height: 2),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                NumberFormat('#,##0.00').format(amount),
                                style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: color),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryRow(double income, double expense) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          if (_totalsCaption.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(_totalsCaption,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurfaceVariant)),
            ),
          Row(
            key: _tourTotalsKey,
            children: [
              _buildSummaryItem(T.get('totalIncome'), income, _incomeColor,
                  Icons.south_west_rounded,
                  expense: false),
              const SizedBox(width: 12),
              _buildSummaryItem(T.get('totalExpense'), expense, _expenseColor,
                  Icons.north_east_rounded,
                  expense: true),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDropdown(String value, List<String> items, IconData icon,
      ValueChanged<String?> onChanged,
      {bool isActive = false}) {
    final currentValue = items.contains(value) ? value : items.first;
    final colors = Theme.of(context).colorScheme;
    const style = TextStyle(fontSize: 13, fontWeight: FontWeight.w600);
    return Container(
      decoration: BoxDecoration(
        color: isActive
            ? colors.primaryContainer
            : colors.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isActive ? colors.primary : Colors.transparent,
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: currentValue,
          // The icon and the padding are part of the button, so all of the
          // chip answers a tap.
          padding: const EdgeInsets.symmetric(horizontal: 10),
          borderRadius: BorderRadius.circular(16),
          menuMaxHeight: 360,
          icon: Icon(Icons.keyboard_arrow_down_rounded,
              size: 20, color: colors.onSurfaceVariant),
          style: style.copyWith(color: colors.onSurface),
          selectedItemBuilder: (context) => [
            for (final val in items)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon,
                    size: 16,
                    color: isActive ? colors.primary : colors.onSurfaceVariant),
                const SizedBox(width: 6),
                ScrambleText(T.get(val)),
              ]),
          ],
          items: [
            for (final val in items)
              DropdownMenuItem(value: val, child: ScrambleText(T.get(val))),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _buildMultiSelectButton({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
    bool isActive = false,
    int selectedCount = 0,
  }) {
    return Semantics(
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
              color: isActive
                  ? Theme.of(context).colorScheme.primaryContainer
                  : Theme.of(context)
                      .colorScheme
                      .surfaceContainerHighest
                      .withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: isActive
                    ? Theme.of(context).colorScheme.primary
                    : Colors.transparent,
                width: 1,
              )),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon,
                  size: 16,
                  color:
                      isActive ? Theme.of(context).colorScheme.primary : null),
              const SizedBox(width: 4),
              Text(label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color:
                        isActive ? Theme.of(context).colorScheme.primary : null,
                  )),
              const SizedBox(width: 4),
              if (isActive) ...[
                Container(
                  constraints: const BoxConstraints(minWidth: 18),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$selectedCount',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onPrimary,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
              // The count takes the arrow's place, so the chip keeps its width
              // and the row does not jump when a filter is on.
              if (!isActive)
                Icon(Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: isActive
                        ? Theme.of(context).colorScheme.primary
                        : null),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchField() {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SizedBox(
        height: 48,
        child: TextField(
          controller: _searchController,
          textInputAction: TextInputAction.search,
          onChanged: (value) => setState(() => _searchQuery = value.trim()),
          decoration: InputDecoration(
            hintText: T.get('search'),
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _searchQuery.isEmpty
                ? null
                : IconButton(
                    tooltip: T.get('clearFilters'),
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  ),
            filled: true,
            fillColor: colors.surfaceContainerHighest.withValues(alpha: 0.5),
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: colors.outlineVariant),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: colors.primary),
            ),
          ),
        ),
      ),
    );
  }

  void _showFilterPanel() {
    final categoryItems = <String, String>{
      for (final category in _categoryIcons.keys) category: shownName(category),
      'transfer': T.get('transfer'),
    };
    final paymentItems = <String, String>{
      for (final payment in _paymentIcons.keys) payment: shownName(payment),
    };
    var draftTypes = Set<String>.from(_selectedTypes);
    var draftCategories = Set<String>.from(_selectedCategories);
    var draftPayments = Set<String>.from(_selectedPayments);
    var draftCategoryFilterActive = _categoryFilterActive;
    var draftPaymentFilterActive = _paymentFilterActive;
    var showAllCategories = false;
    var showAllPayments = false;
    final query = _query;
    final typeCounts = <String, int>{};
    final categoryCounts = <String, int>{};
    final paymentCounts = <String, int>{};
    for (final tx in _cachedTransactionsById.values) {
      if (tx.hiddenFromDashboard) continue;
      final type = tx.category == 'transfer'
          ? 'transfer'
          : tx.isExpense
              ? 'expense'
              : 'income';
      typeCounts[type] = (typeCounts[type] ?? 0) + 1;
      final c = query.categoryOf(tx);
      categoryCounts[c] = (categoryCounts[c] ?? 0) + 1;
      final p = query.paymentOf(tx);
      paymentCounts[p] = (paymentCounts[p] ?? 0) + 1;
    }

    showSafeSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setPanelState) {
          final colors = Theme.of(sheetContext).colorScheme;

          Widget selectionSection({
            required String title,
            required Map<String, String> items,
            required Set<String> selectedItems,
            required bool filterActive,
            required bool showAll,
            required ValueChanged<bool> onShowAllChanged,
            required ValueChanged<bool> onFilterActiveChanged,
            required IconData Function(String key) iconForItem,
            required Color Function(String key) colorForItem,
            required ValueChanged<Set<String>> onSelectionChanged,
            required Map<String, int> counts,
            required IconData titleIcon,
          }) {
            // Every option that exists is listed; the ones used by entries
            // whose category / account was deleted are under "unspecified".
            final visibleItems = items.entries.toList();
            final allSelected =
                items.isNotEmpty && selectedItems.length == items.length;
            // Everything is shown until something is picked, so "all" has
            // no ticks; taking the last tick away brings "all" back.
            final picked =
                !filterActive || allSelected ? const <String>{} : selectedItems;
            void pick(Set<String> next) {
              final all = next.isEmpty || next.length == items.length;
              onSelectionChanged(all ? Set<String>.from(items.keys) : next);
              onFilterActiveChanged(!all);
            }

            final sheetWidth = math.min(
                MediaQuery.sizeOf(sheetContext).width, AppSizes.sheetMaxWidth);
            final optionWidth = Readable.largeText(sheetContext)
                ? sheetWidth - 40
                : (sheetWidth - 50) / 2;

            return Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(titleIcon, size: 18, color: colors.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(title,
                            style: Theme.of(sheetContext)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerHighest
                              .withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          child: Text(
                            picked.isEmpty
                                ? T.get('all')
                                : '${picked.length} ${T.get('selected')}',
                            style: Theme.of(sheetContext)
                                .textTheme
                                .labelSmall
                                ?.copyWith(color: colors.onSurfaceVariant),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: picked.isEmpty
                            ? Text(T.get('filterPick'),
                                style: Theme.of(sheetContext)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(color: colors.onSurfaceVariant))
                            : Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: TextButton(
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8),
                                  ),
                                  onPressed: () => pick(const {}),
                                  child: Text(T.get('clearAll')),
                                ),
                              ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final entry in visibleItems)
                        SizedBox(
                          width: optionWidth,
                          child: Builder(builder: (context) {
                            final isSelected = picked.contains(entry.key);
                            final itemColor = colorForItem(entry.key);
                            return Semantics(
                                checked: isSelected,
                                child: Material(
                                  color: isSelected
                                      ? colors.primaryContainer
                                          .withValues(alpha: 0.5)
                                      : colors.surfaceContainerLow,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                    side: BorderSide(
                                      color: isSelected
                                          ? colors.primary
                                              .withValues(alpha: 0.45)
                                          : colors.outlineVariant
                                              .withValues(alpha: 0.55),
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    onTap: () {
                                      final next = Set<String>.from(picked);
                                      if (next.contains(entry.key)) {
                                        next.remove(entry.key);
                                      } else {
                                        next.add(entry.key);
                                      }
                                      pick(next);
                                    },
                                    child: ConstrainedBox(
                                      constraints:
                                          const BoxConstraints(minHeight: 62),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 34,
                                              height: 34,
                                              decoration: BoxDecoration(
                                                color: itemColor.withValues(
                                                    alpha: 0.12),
                                                shape: BoxShape.circle,
                                              ),
                                              child: Icon(
                                                  iconForItem(entry.key),
                                                  size: 18,
                                                  color: itemColor),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                entry.value,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: Theme.of(sheetContext)
                                                    .textTheme
                                                    .labelMedium
                                                    ?.copyWith(
                                                        color: colors.onSurface,
                                                        height: 1.15),
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            if ((counts[entry.key] ?? 0) > 0)
                                              Padding(
                                                padding: const EdgeInsets.only(
                                                    right: 4),
                                                child: Text(
                                                    '${counts[entry.key]}',
                                                    style: Theme.of(
                                                            sheetContext)
                                                        .textTheme
                                                        .labelSmall
                                                        ?.copyWith(
                                                            color: colors
                                                                .onSurfaceVariant)),
                                              ),
                                            Icon(
                                              isSelected
                                                  ? Icons.check_circle_rounded
                                                  : Icons.circle_outlined,
                                              size: 18,
                                              color: isSelected
                                                  ? colors.primary
                                                  : colors.outline,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ));
                          }),
                        ),
                    ],
                  ),
                ],
              ),
            );
          }

          return SafeArea(
            child: SizedBox(
              height: MediaQuery.sizeOf(sheetContext).height * 0.82,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 16, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: ScrambleText(T.get('filters'),
                              style:
                                  Theme.of(sheetContext).textTheme.titleLarge),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(sheetContext),
                          icon: const Icon(Icons.close_rounded),
                          tooltip: T.get('close'),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                      children: [
                        selectionSection(
                          title: T.get('filterType'),
                          items: {
                            'income': T.get('income'),
                            'expense': T.get('expense'),
                            'transfer': T.get('transfer'),
                          },
                          selectedItems: draftTypes,
                          filterActive: true,
                          showAll: true,
                          onShowAllChanged: (_) {},
                          onFilterActiveChanged: (_) {},
                          iconForItem: (type) => switch (type) {
                            'income' => Icons.arrow_downward_rounded,
                            'expense' => Icons.arrow_upward_rounded,
                            _ => Icons.swap_horiz_rounded,
                          },
                          colorForItem: (type) => switch (type) {
                            'income' => Colors.green,
                            'expense' => Colors.red,
                            _ => Colors.blueGrey,
                          },
                          counts: typeCounts,
                          titleIcon: Icons.swap_vert_rounded,
                          onSelectionChanged: (value) =>
                              setPanelState(() => draftTypes = value),
                        ),
                        selectionSection(
                          title: T.get('filterCategory'),
                          items: categoryItems,
                          selectedItems: draftCategories,
                          filterActive: draftCategoryFilterActive,
                          showAll: showAllCategories,
                          onShowAllChanged: (value) =>
                              setPanelState(() => showAllCategories = value),
                          onFilterActiveChanged: (value) => setPanelState(
                              () => draftCategoryFilterActive = value),
                          iconForItem: _iconOf,
                          colorForItem: _colorOf,
                          counts: categoryCounts,
                          titleIcon: Icons.category_rounded,
                          onSelectionChanged: (value) =>
                              setPanelState(() => draftCategories = value),
                        ),
                        if (_selectedPaymentPage == 0)
                          selectionSection(
                            title: T.get('filterPayment'),
                            items: paymentItems,
                            selectedItems: draftPayments,
                            filterActive: draftPaymentFilterActive,
                            showAll: showAllPayments,
                            onShowAllChanged: (value) =>
                                setPanelState(() => showAllPayments = value),
                            onFilterActiveChanged: (value) => setPanelState(
                                () => draftPaymentFilterActive = value),
                            iconForItem: _paymentIconOf,
                            colorForItem: _paymentColorOf,
                            counts: paymentCounts,
                            titleIcon: Icons.account_balance_wallet_rounded,
                            onSelectionChanged: (value) =>
                                setPanelState(() => draftPayments = value),
                          ),
                      ],
                    ),
                  ),
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () {
                                setState(() {
                                  _selectedTypes = {
                                    'income',
                                    'expense',
                                    'transfer',
                                  };
                                  _selectedCategories.clear();
                                  _selectedPayments.clear();
                                  _categoryFilterActive = false;
                                  _paymentFilterActive = false;
                                });
                                Navigator.pop(sheetContext);
                              },
                              icon: const Icon(Icons.restart_alt_rounded),
                              label: ScrambleText(T.get('clearFilters')),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton(
                              onPressed: () {
                                setState(() {
                                  _selectedTypes = draftTypes;
                                  _selectedCategories = draftCategories;
                                  _selectedPayments = draftPayments;
                                  _categoryFilterActive =
                                      draftCategoryFilterActive;
                                  _paymentFilterActive =
                                      draftPaymentFilterActive;
                                });
                                Navigator.pop(sheetContext);
                              },
                              child: ScrambleText(T.get('apply')),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildFilterBar() {
    final activeSelections =
        (_selectedTypes.length == 3 ? 0 : _selectedTypes.length) +
            (_categoryFilterActive ? 1 : 0) +
            (_selectedPaymentPage == 0 && _paymentFilterActive ? 1 : 0);
    // Goes on to a second line where it has to: the filter button used to
    // sit outside a narrow screen with nothing to say it was there.
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _buildDropdown(
            _groupType,
            _groupTypeOptions,
            Icons.date_range_rounded,
            _updateGroupType,
            isActive: _groupType != 'monthly',
          ),
          _buildDropdown(
            _sortOrder,
            _sortOrderOptions,
            Icons.sort_rounded,
            _updateSortOrder,
            isActive: _sortOrder != 'newest',
          ),
          _buildMultiSelectButton(
            label: T.get('filters'),
            icon: Icons.tune_rounded,
            isActive: activeSelections > 0,
            selectedCount: activeSelections,
            onTap: _showFilterPanel,
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryField({
    required String selected,
    required ValueChanged<String?> onChanged,
    required StateSetter setModalState,
    bool outlined = false,
  }) {
    List<DropdownMenuItem<String>> items = _categoryIcons.keys.map((cat) {
      return DropdownMenuItem(
        value: cat,
        child: Row(
          children: [
            Icon(_iconOf(cat), color: _colorOf(cat), size: 20),
            const SizedBox(width: 8),
            Flexible(
                child: Text(shownName(cat), overflow: TextOverflow.ellipsis)),
          ],
        ),
      );
    }).toList();

    if (selected == 'transfer') {
      items.add(
        DropdownMenuItem(
          value: 'transfer',
          child: Row(
            children: [
              const Icon(Icons.swap_horiz_rounded,
                  color: Colors.blueGrey, size: 20),
              const SizedBox(width: 8),
              ScrambleText(T.get('transfer')),
            ],
          ),
        ),
      );
    }

    final selectedValue =
        (_categoryIcons.containsKey(selected) || selected == 'transfer')
            ? selected
            : _categoryIcons.keys.first;

    return Row(
      children: [
        Expanded(
          child: DropdownButtonFormField<String>(
            initialValue: selectedValue,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: T.get('categoryLabel'),
              border: outlined ? const OutlineInputBorder() : null,
            ),
            items: items,
            onChanged: (val) {
              if (val != null) {
                onChanged(val);
              }
            },
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          icon: const Icon(Icons.add_circle_outline_rounded, size: 28),
          color: Theme.of(context).colorScheme.primary,
          tooltip: T.get('addCategory'),
          onPressed: () {
            _showQuickAddCategoryDialog(setModalState, (newCat) {
              onChanged(newCat);
            });
          },
        ),
      ],
    );
  }

  Widget _buildPaymentField({
    required String selected,
    required ValueChanged<String?> onChanged,
    required StateSetter setModalState,
    bool outlined = false,
  }) {
    List<DropdownMenuItem<String>> paymentItems =
        _paymentIcons.keys.map((method) {
      return DropdownMenuItem(
        value: method,
        child: Row(
          children: [
            Icon(_paymentIconOf(method),
                color: _paymentColorOf(method), size: 20),
            const SizedBox(width: 8),
            Flexible(
                child:
                    Text(shownName(method), overflow: TextOverflow.ellipsis)),
          ],
        ),
      );
    }).toList();

    final selectedValue = _paymentIcons.containsKey(selected)
        ? selected
        : _paymentIcons.keys.first;

    return Row(
      children: [
        Expanded(
          child: DropdownButtonFormField<String>(
            initialValue: selectedValue,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: T.get('paymentMethodLabel'),
              border: outlined ? const OutlineInputBorder() : null,
            ),
            items: paymentItems,
            onChanged: (val) {
              if (val != null) {
                onChanged(val);
              }
            },
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          icon: const Icon(Icons.add_circle_outline_rounded, size: 28),
          color: Theme.of(context).colorScheme.primary,
          tooltip: T.get('addPayment'),
          onPressed: () {
            _showQuickAddPaymentDialog(setModalState, (newPay) {
              onChanged(newPay);
            });
          },
        ),
      ],
    );
  }

  void _showEditDialog(TransactionModel tx) {
    var title = tx.title;
    var amountText = tx.amount.toStringAsFixed(2);
    final referenceField = GlobalKey<FormFieldState<String>>();
    var isSaving = false;
    var isReadingSlip = false;
    var dateEdited = false;
    var timeEdited = false;
    String? slipMessage;
    DateTime transactionDate = tx.date;
    String selectedCategory =
        (_categoryIcons.containsKey(tx.category) || tx.category == 'transfer')
            ? tx.category
            : _categoryIcons.keys.first;
    String selectedPaymentMethod = _paymentIcons.containsKey(tx.paymentMethod)
        ? tx.paymentMethod
        : _paymentIcons.keys.first;

    final editColor = tx.category == 'transfer'
        ? Colors.blue
        : tx.isExpense
            ? Colors.red
            : Colors.green;
    showSafeSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setStateDialog) {
          Future<void> readSlipDetails() async {
            setStateDialog(() {
              isReadingSlip = true;
              slipMessage = T.get('slipOcrProcessing');
            });
            String? message;
            try {
              final image = await _chooseSlipImage(ctx);
              if (image == null || !ctx.mounted) return;
              final result = await _readSlipImage(image);
              if (!ctx.mounted) return;
              final field = referenceField.currentState;
              final currentNumber = field?.value?.trim() ?? '';
              if (result.referenceNumber case final number?) {
                if (!result.hasTruncatedReference ||
                    currentNumber.isEmpty ||
                    currentNumber.endsWith('…')) {
                  field?.didChange(number);
                }
              }
              transactionDate = _dateTimeFromSlip(
                result,
                transactionDate,
                fallback: tx.date,
                keepDate: dateEdited,
                keepTime: timeEdited,
              );
              message = _slipReviewMessage(
                result,
                checkAmount: false,
              );
            } catch (error) {
              debugPrint('Could not read slip details: $error');
              message = T.get('slipOcrFailed');
            } finally {
              if (ctx.mounted) {
                setStateDialog(() {
                  isReadingSlip = false;
                  slipMessage = message;
                });
              }
            }
          }

          return Padding(
            padding: EdgeInsets.fromLTRB(
                20, 0, 20, 12 + MediaQuery.viewInsetsOf(context).bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(children: [
                          Expanded(
                            child: Text(T.get('edit'),
                                style: const TextStyle(
                                    fontSize: 22, fontWeight: FontWeight.w800)),
                          ),
                          // The slip this transaction came from, when kept.
                          if (tx.slipImage.isNotEmpty)
                            IconButton.filledTonal(
                              tooltip: T.get('viewOriginalSlip'),
                              icon: const Icon(Icons.receipt_long_rounded),
                              onPressed: () async {
                                final file =
                                    await SlipImageStore.find(tx.slipImage);
                                if (!ctx.mounted) return;
                                if (file == null) {
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                      SnackBar(
                                          content:
                                              Text(T.get('obSlipImageGone'))));
                                  return;
                                }
                                await showSlipViewer(ctx, file.path);
                              },
                            ),
                        ]),
                        const SizedBox(height: 14),
                        // Amount first and large, tinted by the kind of transaction.
                        Container(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(22),
                            gradient: LinearGradient(
                              colors: [
                                editColor.withValues(alpha: .16),
                                editColor.withValues(alpha: .05)
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            border: Border.all(
                                color: editColor.withValues(alpha: .35)),
                          ),
                          child: Column(children: [
                            Text(T.get('amountLabel'),
                                style: TextStyle(
                                    color: editColor,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13)),
                            MediaQuery.withClampedTextScaling(
                              maxScaleFactor: 1.15,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(Money.symbol,
                                      style: TextStyle(
                                          fontSize: 30,
                                          fontWeight: FontWeight.w800,
                                          color: editColor)),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: IntrinsicWidth(
                                      child: ConstrainedBox(
                                        constraints:
                                            const BoxConstraints(minWidth: 90),
                                        child: TextFormField(
                                          initialValue: amountText,
                                          onChanged: (value) =>
                                              amountText = value,
                                          textAlign: TextAlign.center,
                                          keyboardType: const TextInputType
                                              .numberWithOptions(decimal: true),
                                          textInputAction: TextInputAction.next,
                                          style: TextStyle(
                                              fontSize: 38,
                                              fontWeight: FontWeight.w800,
                                              color: editColor),
                                          decoration: const InputDecoration(
                                            filled: false,
                                            border: InputBorder.none,
                                            enabledBorder: InputBorder.none,
                                            focusedBorder: InputBorder.none,
                                            isDense: true,
                                            contentPadding: EdgeInsets.zero,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ]),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                            initialValue: title,
                            onChanged: (value) => title = value,
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(
                                labelText: T.get('titleLabel'),
                                prefixIcon: const Icon(Icons.edit_rounded))),
                        const SizedBox(height: 14),
                        _buildDateTimeControls(
                          pickerContext: context,
                          value: transactionDate,
                          enabled: !isReadingSlip && !isSaving,
                          onDateEdited: () => dateEdited = true,
                          onTimeEdited: () => timeEdited = true,
                          onChanged: (value) =>
                              setStateDialog(() => transactionDate = value),
                        ),
                        const SizedBox(height: 16),
                        _buildCategoryField(
                          selected: selectedCategory,
                          setModalState: setStateDialog,
                          onChanged: (val) =>
                              setStateDialog(() => selectedCategory = val!),
                        ),
                        const SizedBox(height: 16),
                        _buildPaymentField(
                          selected: selectedPaymentMethod,
                          setModalState: setStateDialog,
                          onChanged: (val) => setStateDialog(
                              () => selectedPaymentMethod = val!),
                        ),
                        const SizedBox(height: 16),
                        _buildReferenceNumberField(
                          referenceField,
                          initialValue: tx.referenceNumber,
                          enabled: !isReadingSlip && !isSaving,
                        ),
                        if (_supportsSlipOcr)
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: TextButton.icon(
                              onPressed: isReadingSlip || isSaving
                                  ? null
                                  : readSlipDetails,
                              icon: const Icon(Icons.document_scanner_rounded),
                              label: ScrambleText(
                                  T.get('readSlipDateTimeAndReference')),
                            ),
                          ),
                        if (slipMessage != null)
                          Text(
                            slipMessage!,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        if (tx.category != 'transfer') ...[
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: tx.isBalanceFill
                                ? FilledButton.tonalIcon(
                                    onPressed: isSaving
                                        ? null
                                        : () {
                                            Navigator.pop(ctx);
                                            _showSplitSheet(tx);
                                          },
                                    icon: const Icon(Icons.call_split_rounded),
                                    label: Text(T.get('splitEntry')),
                                  )
                                : OutlinedButton.icon(
                                    onPressed: isSaving
                                        ? null
                                        : () {
                                            Navigator.pop(ctx);
                                            _showSplitSheet(tx);
                                          },
                                    icon: const Icon(Icons.call_split_rounded),
                                    label: Text(T.get('splitEntry')),
                                  ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        // The same as swiping the entry in the list, for
                        // those who never found that, or have no touch screen.
                        if (!tx.isBalanceFill)
                          Wrap(spacing: 8, children: [
                            TextButton.icon(
                              onPressed: isSaving
                                  ? null
                                  : () {
                                      Navigator.pop(ctx);
                                      _hideTransactionFromDashboard(
                                          this.context, tx,
                                          hidden: !tx.hiddenFromDashboard);
                                    },
                              icon: Icon(
                                  tx.hiddenFromDashboard
                                      ? Icons.visibility_rounded
                                      : Icons.visibility_off_rounded,
                                  size: 20),
                              label: Text(T.get(tx.hiddenFromDashboard
                                  ? 'showOnDashboard'
                                  : 'hideFromDashboard')),
                            ),
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                  foregroundColor: _expenseColor),
                              onPressed: isSaving
                                  ? null
                                  : () async {
                                      if (await _confirmDelete(ctx) != true ||
                                          !ctx.mounted) {
                                        return;
                                      }
                                      Navigator.pop(ctx);
                                      _handleDelete(tx);
                                    },
                              icon: const Icon(Icons.delete_rounded, size: 20),
                              label: Text(T.get('delete')),
                            ),
                          ]),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: SelectableText(
                            '${T.get('firebaseDocumentId')} ${tx.id}',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Always visible, however long the form is.
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: ScrambleText(T.get('cancel'))),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: isReadingSlip || isSaving
                          ? null
                          : () async {
                              final referenceNumber =
                                  referenceField.currentState?.value ??
                                      tx.referenceNumber;
                              final amount = double.tryParse(
                                  amountText.replaceAll(',', ''));
                              setStateDialog(() => isSaving = true);
                              try {
                                await _transactionsCollection
                                    .doc(tx.id)
                                    .update({
                                  'title': title.trim(),
                                  'amount': amount != null && amount.isFinite
                                      ? amount
                                      : tx.amount,
                                  'date': transactionDate.toIso8601String(),
                                  'category': selectedCategory,
                                  'paymentMethod': selectedPaymentMethod,
                                  if (TransactionModel.isFutureDay(
                                      transactionDate))
                                    'hiddenFromDashboard': true,
                                  ...TransactionModel.referenceFields(
                                      referenceNumber),
                                  'updatedAt': DateTime.now().toIso8601String(),
                                });
                                unawaited(_learnFromEdit(
                                  tx,
                                  title: title.trim(),
                                  amount: amount != null && amount.isFinite
                                      ? amount
                                      : tx.amount,
                                  date: transactionDate,
                                  category: selectedCategory,
                                  payment: selectedPaymentMethod,
                                ));
                                if (!ctx.mounted) return;
                                if (ModalRoute.of(ctx)?.isCurrent == true) {
                                  Navigator.pop(ctx);
                                } else {
                                  setStateDialog(() => isSaving = false);
                                }
                              } catch (_) {
                                if (!ctx.mounted) return;
                                setStateDialog(() => isSaving = false);
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  SnackBar(
                                      content:
                                          ScrambleText(T.get('saveError'))),
                                );
                              }
                            },
                      child: ScrambleText(T.get('save')),
                    ),
                  ),
                ]),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Splits an entry into several: each part becomes its own entry (same
  /// date, account and direction) and what is left stays in the original.
  /// Made for the automatic fill entry, whose money usually came from
  /// several places that had no slip (salary, gifts, ...).
  Future<void> _showSplitSheet(TransactionModel tx) async {
    final total = Money.fromBaht(tx.amount);
    final parts = <({
      TextEditingController title,
      TextEditingController amount,
      ValueNotifier<String> category,
    })>[];
    final categories = _categoryIcons.keys.toList();
    void addPart() => parts.add((
          title: TextEditingController(),
          amount: TextEditingController(),
          category: ValueNotifier(categories.contains(tx.category)
              ? tx.category
              : categories.first),
        ));
    addPart();
    var saving = false;
    final kindColor = tx.isExpense ? _expenseColor : _incomeColor;

    final done = await showSafeSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(builder: (context, setSheet) {
        final scheme = Theme.of(context).colorScheme;
        final used =
            parts.fold<int>(0, (t, p) => t + (Money.parse(p.amount.text) ?? 0));
        final left = total - used;
        final valid = left >= 0 &&
            parts.any((p) => (Money.parse(p.amount.text) ?? 0) > 0);

        Future<void> save() async {
          setSheet(() => saving = true);
          try {
            final batch = FirebaseFirestore.instance.batch();
            for (final p in parts) {
              final satang = Money.parse(p.amount.text) ?? 0;
              if (satang <= 0) continue;
              batch.set(_transactionsCollection.doc(), {
                'title': p.title.text.trim().isEmpty
                    ? tx.title
                    : p.title.text.trim(),
                'amount': Money.toBaht(satang),
                'date': tx.date.toIso8601String(),
                'isExpense': tx.isExpense ? 1 : 0,
                'category': p.category.value,
                'paymentMethod': tx.paymentMethod,
                'splitFrom': tx.id,
                ...TransactionModel.referenceFields(''),
              });
            }
            final original = _transactionsCollection.doc(tx.id);
            if (left == 0) {
              batch.update(
                  original, {'deletedAt': FieldValue.serverTimestamp()});
            } else {
              batch.update(original, {
                'amount': Money.toBaht(left),
                'updatedAt': DateTime.now().toIso8601String(),
              });
            }
            await batch.commit().timeout(const Duration(seconds: 20));
            if (ctx.mounted) Navigator.pop(ctx, true);
          } catch (_) {
            if (!ctx.mounted) return;
            setSheet(() => saving = false);
            ScaffoldMessenger.of(ctx)
                .showSnackBar(SnackBar(content: Text(T.get('saveError'))));
          }
        }

        return Padding(
          padding: EdgeInsets.fromLTRB(
              20, 0, 20, 12 + MediaQuery.viewInsetsOf(context).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(T.get('splitTitle'),
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(T.get('splitDesc'),
                  style:
                      TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
              const SizedBox(height: 14),
              // What is left in the original entry, live.
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: (left < 0 ? scheme.error : kindColor)
                      .withValues(alpha: .1),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                      color: (left < 0 ? scheme.error : kindColor)
                          .withValues(alpha: .35)),
                ),
                child: Row(children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tx.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                        Text(
                            left < 0
                                ? T.get('splitOver')
                                : T.get('splitRemaining'),
                            style: TextStyle(
                                fontSize: 12,
                                color: left < 0
                                    ? scheme.error
                                    : scheme.onSurfaceVariant)),
                      ],
                    ),
                  ),
                  Text(Money.format(left, withSymbol: true),
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: left < 0 ? scheme.error : kindColor)),
                ]),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, p) in parts.indexed)
                        Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // Same height with or without the remove
                                // button, so nothing jumps when a part is
                                // added.
                                SizedBox(
                                  height: 40,
                                  child: Row(children: [
                                    Expanded(
                                      child: Text(
                                          T
                                              .get('splitPart')
                                              .replaceAll('{n}', '${i + 1}'),
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w800)),
                                    ),
                                    if (parts.length > 1)
                                      IconButton(
                                        tooltip: T.get('delete'),
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () =>
                                            setSheet(() => parts.removeAt(i)),
                                        icon: const Icon(Icons.close_rounded,
                                            size: 20),
                                      ),
                                  ]),
                                ),
                                // Each field's label sits on its top border
                                // and rises above it (Thai letters are tall),
                                // so every field gets room above it: the
                                // label never touches the heading or the
                                // field before.
                                const SizedBox(height: 12),
                                TextField(
                                  controller: p.title,
                                  decoration: InputDecoration(
                                    labelText: T.get('titleLabel'),
                                    hintText: T.get('splitPartHint'),
                                    floatingLabelBehavior:
                                        FloatingLabelBehavior.always,
                                    prefixIcon: const Icon(Icons.edit_rounded),
                                  ),
                                ),
                                const SizedBox(height: 20),
                                TextField(
                                  controller: p.amount,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                          decimal: true),
                                  onChanged: (_) => setSheet(() {}),
                                  style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700),
                                  decoration: InputDecoration(
                                    labelText: T.get('amountLabel'),
                                    hintText: '0.00',
                                    floatingLabelBehavior:
                                        FloatingLabelBehavior.always,
                                    prefixText: '${Money.symbol} ',
                                  ),
                                ),
                                const SizedBox(height: 20),
                                ValueListenableBuilder<String>(
                                  valueListenable: p.category,
                                  builder: (context, value, _) =>
                                      DropdownButtonFormField<String>(
                                    initialValue: value,
                                    isExpanded: true,
                                    decoration: InputDecoration(
                                        labelText: T.get('categoryLabel')),
                                    items: [
                                      for (final c in categories)
                                        DropdownMenuItem(
                                          value: c,
                                          child: Row(children: [
                                            Icon(_iconOf(c),
                                                color: _colorOf(c), size: 19),
                                            const SizedBox(width: 8),
                                            Expanded(
                                                child: Text(shownName(c),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis)),
                                          ]),
                                        ),
                                    ],
                                    onChanged: (v) {
                                      if (v != null) p.category.value = v;
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      OutlinedButton.icon(
                        onPressed: () => setSheet(addPart),
                        icon: const Icon(Icons.add_rounded),
                        label: Text(T.get('splitAddPart')),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 54,
                child: FilledButton.icon(
                  onPressed: !valid || saving ? null : save,
                  icon: saving
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.call_split_rounded),
                  label: Text(T.get('splitSave'),
                      style: const TextStyle(fontSize: 16)),
                ),
              ),
            ],
          ),
        );
      }),
    );
    if (done == true && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(T.get('splitDone'))));
    }
  }

  Widget _buildReferenceNumberField(
    GlobalKey<FormFieldState<String>> fieldKey, {
    String initialValue = '',
    bool enabled = true,
  }) {
    return TextFormField(
      key: fieldKey,
      initialValue: initialValue,
      enabled: enabled,
      textInputAction: TextInputAction.done,
      autocorrect: false,
      enableSuggestions: false,
      decoration: InputDecoration(
        labelText: T.get('transactionReference'),
        prefixIcon: const Icon(Icons.tag_rounded),
      ),
    );
  }

  Widget _buildDateTimeControls({
    required BuildContext pickerContext,
    required DateTime value,
    required ValueChanged<DateTime> onChanged,
    bool showLabel = true,
    bool enabled = true,
    VoidCallback? onDateEdited,
    VoidCallback? onTimeEdited,
  }) {
    final locale = languageNotifier.value == 'th' ? 'th' : 'en';
    final theme = Theme.of(pickerContext);
    final buttonStyle = TextButton.styleFrom(
      alignment: AlignmentDirectional.centerStart,
      padding: const EdgeInsets.symmetric(horizontal: 8),
    );

    Future<void> pickDate() async {
      final firstDate = DateTime(1900);
      final lastDate = DateTime.now().add(const Duration(days: 365));
      final initialDate = value.isBefore(firstDate)
          ? firstDate
          : value.isAfter(lastDate)
              ? lastDate
              : value;
      final date = await showDatePicker(
        context: pickerContext,
        initialDate: initialDate,
        firstDate: firstDate,
        lastDate: lastDate,
      );
      if (date == null || !pickerContext.mounted) return;
      onDateEdited?.call();
      onChanged(DateTime(
        date.year,
        date.month,
        date.day,
        value.hour,
        value.minute,
        value.second,
        value.millisecond,
        value.microsecond,
      ));
    }

    Future<void> pickTime() async {
      final time = await showTimePicker(
        context: pickerContext,
        initialTime: TimeOfDay.fromDateTime(value),
      );
      if (time == null || !pickerContext.mounted) return;
      onTimeEdited?.call();
      onChanged(DateTime(
        value.year,
        value.month,
        value.day,
        time.hour,
        time.minute,
        value.second,
        value.millisecond,
        value.microsecond,
      ));
    }

    Widget control(IconData icon, String label, VoidCallback onPressed) {
      return TextButton(
        style: buttonStyle,
        onPressed: enabled ? onPressed : null,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18),
            const SizedBox(width: 8),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(label),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showLabel)
          ScrambleText(
            T.get('transactionDateTime'),
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        Row(
          children: [
            Flexible(
              flex: 3,
              child: control(
                Icons.calendar_today_rounded,
                DateFormat('dd/MM/yyyy', locale).format(value),
                pickDate,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              flex: 2,
              child: control(
                Icons.schedule_rounded,
                DateFormat(value.second == 0 ? 'HH:mm' : 'HH:mm:ss', locale)
                    .format(value),
                pickTime,
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _toggleTransactionSelection(TransactionModel tx) {
    setState(() {
      if (!_selectedTransactionIds.add(tx.id)) {
        _selectedTransactionIds.remove(tx.id);
      }
      _selectedChartCategory = null;
    });
  }

  void _clearTransactionSelection() {
    if (_selectedTransactionIds.isEmpty) return;
    setState(() {
      _selectedTransactionIds.clear();
      _selectedChartCategory = null;
    });
  }

  /// What "select all" picks: shown entries, not hidden ones and not the
  /// app's carried-balance entries.
  Iterable<TransactionModel> get _selectableVisible =>
      _cachedVisibleTransactions
          .where((tx) => !tx.hiddenFromDashboard && !tx.isBalanceFill);

  bool get _allVisibleSelected {
    final selectable = _selectableVisible;
    return selectable.isNotEmpty &&
        selectable.every((tx) => _selectedTransactionIds.contains(tx.id));
  }

  /// Selects every transaction the current filters show, or clears the
  /// selection when they are all selected already.
  void _toggleSelectAllVisible() {
    setState(() {
      if (_allVisibleSelected) {
        _selectedTransactionIds.clear();
      } else {
        _selectedTransactionIds.addAll(_selectableVisible.map((tx) => tx.id));
      }
    });
  }

  /// The action bar shown at the bottom while entries are picked. It sits
  /// below the page instead of inside it, so picking an entry never moves
  /// the list under the finger; every action is labelled, and the net of
  /// the picked entries is shown in full.
  Widget _buildSelectionBar() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final count = _selectedTransactionIds.length;
    final net = _selectedTransactionIds
        .map((id) => _cachedTransactionsById[id])
        .whereType<TransactionModel>()
        .fold<double>(
            0, (t, tx) => t + (tx.isExpense ? -tx.amount : tx.amount));
    final netColor = net < 0
        ? _expenseColor
        : net > 0
            ? _incomeColor
            : colors.onSurfaceVariant;
    final netLabel = NumberFormat.currency(
      locale: languageNotifier.value == 'th' ? 'th' : 'en',
      symbol: '฿',
      decimalDigits: 2,
    ).format(net);
    final allSelected = _allVisibleSelected;
    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        padding: const EdgeInsets.fromLTRB(6, 6, 12, 12),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(26),
          border:
              Border.all(color: colors.outlineVariant.withValues(alpha: .5)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .28),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: T.get('cancel'),
                  onPressed: _clearTransactionSelection,
                  icon: const Icon(Icons.close_rounded),
                ),
                const SizedBox(width: 2),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 160),
                        child: Text(
                          '$count ${T.get('selectedTransactions')}',
                          key: ValueKey<int>(count),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text.rich(
                          TextSpan(children: [
                            TextSpan(
                              text: '${T.get('selectedNet')}  ',
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(color: colors.onSurfaceVariant),
                            ),
                            TextSpan(
                              text: netLabel,
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: netColor,
                                fontWeight: FontWeight.w800,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ],
                              ),
                            ),
                          ]),
                          maxLines: 1,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: _toggleSelectAllVisible,
                  icon: Icon(
                    allSelected
                        ? Icons.remove_done_rounded
                        : Icons.done_all_rounded,
                    size: 18,
                  ),
                  label: Text(T.get(allSelected ? 'clearAll' : 'selectAll')),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16)),
                      ),
                      onPressed: _showBulkEditSheet,
                      icon: const Icon(Icons.edit_rounded, size: 20),
                      label: Text(T.get('editSelected'),
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        backgroundColor: const Color(0xFFC42B32),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16)),
                      ),
                      onPressed: _deleteSelectedTransactions,
                      icon: const Icon(Icons.delete_outline_rounded, size: 20),
                      label: Text('${T.get('delete')} $count',
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteSelectedTransactions() async {
    final ids = _selectedTransactionIds.toList();
    if (ids.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.delete_sweep_rounded),
        title: ScrambleText(T.get('deleteConfirmTitle')),
        content: Text(T
            .get('deleteSelectedConfirmContent')
            .replaceAll('{count}', ids.length.toString())),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: ScrambleText(T.get('cancel'))),
          FilledButton.icon(
              onPressed: () => Navigator.pop(dialogContext, true),
              icon: const Icon(Icons.delete_outline_rounded),
              label: ScrambleText(T.get('moveToTrash'))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      for (var i = 0; i < ids.length; i += 400) {
        final batch = FirebaseFirestore.instance.batch();
        for (final id in ids.skip(i).take(400)) {
          batch.update(_transactionsCollection.doc(id),
              {'deletedAt': FieldValue.serverTimestamp()});
        }
        await batch.commit();
      }
      if (!mounted) return;
      setState(() => _selectedTransactionIds.clear());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            T
                .get('deleteSelectedSuccess')
                .replaceAll('{count}', ids.length.toString()),
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: ScrambleText(T.get('saveError'))));
    }
  }

  void _showBulkEditSheet() {
    if (_selectedTransactionIds.isEmpty) return;
    var selectedCategory = _categoryIcons.keys.first;
    var selectedPayment = _paymentIcons.keys.first;
    final selectedTransactions = _selectedTransactionIds
        .map((id) => _cachedTransactionsById[id])
        .whereType<TransactionModel>()
        .toList();
    var selectedDateTime = selectedTransactions.isEmpty
        ? DateTime.now()
        : selectedTransactions.first.date;
    var changeCategory = false;
    var changePayment = false;
    var changeDateTime = false;

    showSafeSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            MediaQuery.viewInsetsOf(sheetContext).bottom +
                MediaQuery.viewPaddingOf(sheetContext).bottom +
                24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  CircleAvatar(
                      backgroundColor:
                          Theme.of(sheetContext).colorScheme.primaryContainer,
                      child: Icon(Icons.edit_note_rounded,
                          color: Theme.of(sheetContext).colorScheme.primary)),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        ScrambleText(T.get('editSelected'),
                            style: Theme.of(sheetContext)
                                .textTheme
                                .titleLarge
                                ?.copyWith(fontWeight: FontWeight.w800)),
                        Text(
                            '${_selectedTransactionIds.length} ${T.get('selectedTransactions')}',
                            style: Theme.of(sheetContext).textTheme.bodySmall),
                      ])),
                ]),
                const SizedBox(height: 20),
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          secondary: Icon(
                            Icons.event_available_rounded,
                            color: Theme.of(sheetContext).colorScheme.primary,
                          ),
                          title: ScrambleText(
                            T.get('changeDateTime'),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          value: changeDateTime,
                          onChanged: (value) => setSheetState(
                            () => changeDateTime = value ?? false,
                          ),
                        ),
                        if (changeDateTime)
                          Padding(
                            padding: const EdgeInsets.only(
                              left: 4,
                              right: 4,
                              bottom: 8,
                            ),
                            child: _buildDateTimeControls(
                              pickerContext: sheetContext,
                              value: selectedDateTime,
                              showLabel: false,
                              onChanged: (value) => setSheetState(
                                () => selectedDateTime = value,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(children: [
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            secondary: Icon(Icons.category_rounded,
                                color:
                                    Theme.of(sheetContext).colorScheme.primary),
                            title: ScrambleText(T.get('changeCategory'),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                            value: changeCategory,
                            onChanged: (value) => setSheetState(
                                () => changeCategory = value ?? false),
                          ),
                          if (changeCategory)
                            Padding(
                                padding: const EdgeInsets.only(
                                    left: 4, right: 4, bottom: 8),
                                child: _buildCategoryField(
                                  selected: selectedCategory,
                                  setModalState: setSheetState,
                                  onChanged: (value) => setSheetState(() =>
                                      selectedCategory =
                                          value ?? selectedCategory),
                                  outlined: true,
                                )),
                        ]))),
                const SizedBox(height: 12),
                Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(children: [
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            secondary: Icon(
                                Icons.account_balance_wallet_rounded,
                                color: Theme.of(sheetContext)
                                    .colorScheme
                                    .tertiary),
                            title: ScrambleText(T.get('changePayment'),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                            value: changePayment,
                            onChanged: (value) => setSheetState(
                                () => changePayment = value ?? false),
                          ),
                          if (changePayment)
                            Padding(
                                padding: const EdgeInsets.only(
                                    left: 4, right: 4, bottom: 8),
                                child: _buildPaymentField(
                                  selected: selectedPayment,
                                  setModalState: setSheetState,
                                  onChanged: (value) => setSheetState(() =>
                                      selectedPayment =
                                          value ?? selectedPayment),
                                  outlined: true,
                                )),
                        ]))),
                const SizedBox(height: 22),
                Row(children: [
                  Expanded(
                      child: OutlinedButton.icon(
                          onPressed: () => Navigator.pop(sheetContext),
                          icon: const Icon(Icons.close_rounded),
                          label: ScrambleText(T.get('cancel')))),
                  const SizedBox(width: 12),
                  Expanded(
                      child: FilledButton.icon(
                    onPressed: !changeCategory &&
                            !changePayment &&
                            !changeDateTime
                        ? null
                        : () async {
                            final updatedAt = DateTime.now().toIso8601String();
                            final ids = _selectedTransactionIds.toList();
                            try {
                              for (var start = 0;
                                  start < ids.length;
                                  start += 450) {
                                final chunk = ids.skip(start).take(450);
                                final chunkBatch =
                                    FirebaseFirestore.instance.batch();
                                for (final id in chunk) {
                                  final updates = <String, dynamic>{
                                    'updatedAt': updatedAt,
                                  };
                                  if (changeDateTime) {
                                    updates['date'] =
                                        selectedDateTime.toIso8601String();
                                  }
                                  if (changeCategory) {
                                    updates['category'] = selectedCategory;
                                  }
                                  if (changePayment) {
                                    updates['paymentMethod'] = selectedPayment;
                                  }
                                  chunkBatch.update(
                                    _transactionsCollection.doc(id),
                                    updates,
                                  );
                                }
                                await chunkBatch.commit();
                              }
                              if (mounted) {
                                setState(() => _selectedTransactionIds.clear());
                              }
                              if (sheetContext.mounted) {
                                Navigator.pop(sheetContext);
                              }
                            } catch (_) {
                              if (sheetContext.mounted) {
                                ScaffoldMessenger.of(sheetContext).showSnackBar(
                                  SnackBar(
                                      content:
                                          ScrambleText(T.get('saveError'))),
                                );
                              }
                            }
                          },
                    icon: const Icon(Icons.check_rounded),
                    label: ScrambleText(T.get('save')),
                  )),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool get _supportsSlipOcr => SlipReaderService.supported;

  Future<XFile?> _chooseSlipImage(BuildContext context) async {
    final source = await showSafeSheet<ImageSource>(
      context: context,
      builder: (sourceContext) => SafeArea(
        child: SheetBody(
          children: [
            SheetHeader(
              icon: Icons.receipt_long_rounded,
              title: T.get('slipTransactionTitle'),
            ),
            SheetChoice(
              icon: Icons.photo_camera_rounded,
              title: T.get('takeSlipPhoto'),
              color: Colors.teal,
              onTap: () => Navigator.pop(sourceContext, ImageSource.camera),
            ),
            SheetChoice(
              icon: Icons.photo_library_rounded,
              title: T.get('chooseSlipImage'),
              color: Colors.indigo,
              onTap: () => Navigator.pop(sourceContext, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !context.mounted) return null;
    return ImagePicker().pickImage(source: source);
  }

  Future<SlipOcrResult> _readSlipImage(XFile image) async {
    final qr = await SlipReaderService.readQr(image.path);
    final recognizer = TextRecognizer();
    SlipOcrResult latinResult;
    try {
      latinResult =
          SlipOcrParser.parse(await _recognizeText(recognizer, image.path));
    } catch (_) {
      final thaiResult = await _readThaiSlip(image.path);
      if (thaiResult != null) return qr?.applyTo(thaiResult) ?? thaiResult;
      rethrow;
    } finally {
      try {
        await recognizer.close();
      } catch (error) {
        debugPrint('Could not close the slip text recognizer: $error');
      }
    }
    final result = await _enrichSlipWithThaiText(latinResult, image.path);
    return qr?.applyTo(result) ?? result;
  }

  Future<SlipOcrResult?> _readThaiSlip(String imagePath) =>
      SlipReaderService.readThai(imagePath);

  Future<SlipOcrResult> _enrichSlipWithThaiText(
    SlipOcrResult latin,
    String imagePath,
  ) =>
      SlipReaderService.enrichWithThai(latin, imagePath);

  DateTime _dateTimeFromSlip(
    SlipOcrResult result,
    DateTime current, {
    DateTime? fallback,
    bool keepDate = false,
    bool keepTime = false,
  }) {
    final baseline = fallback ?? current;
    final date = keepDate ? current : result.date ?? baseline;
    final slipClock = result.hasTime ? result.date : null;
    final clock = keepTime ? current : slipClock ?? baseline;
    if (identical(date, clock)) return date;
    return DateTime(
      date.year,
      date.month,
      date.day,
      clock.hour,
      clock.minute,
      clock.second,
      clock.millisecond,
      clock.microsecond,
    );
  }

  String _slipReviewMessage(
    SlipOcrResult result, {
    bool checkAmount = true,
  }) {
    final messages = [
      if (checkAmount && result.amount == null) T.get('slipOcrNoAmount'),
      if (result.hasTruncatedReference) T.get('slipOcrTruncatedReference'),
      if (result.referenceNumber == null) T.get('slipOcrNoReference'),
      if (result.date == null || !result.hasTime) T.get('slipOcrCheckDateTime'),
    ];
    return messages.isEmpty ? T.get('slipOcrReview') : messages.join('\n');
  }

  /// One sheet for expense, income and transfer (see add_transaction_sheet).
  /// What the app has learned from saved transactions. Built from history
  /// the first time, then kept up to date as transactions are saved.
  Future<SmartMemory> _loadMemory() async {
    try {
      final memory = await SmartMemoryStore.load();
      if (!memory.bootstrapped) {
        memory.learnFromHistory(_cachedAvailableTransactions);
        await SmartMemoryStore.save(memory);
      }
      return memory;
    } catch (error) {
      debugPrint('Could not load the smart memory: $error');
      return SmartMemory();
    }
  }

  /// An edit replaces what was learned from the old values.
  Future<void> _learnFromEdit(
    TransactionModel old, {
    required String title,
    required double amount,
    required DateTime date,
    required String category,
    required String payment,
  }) async {
    try {
      if (old.category == 'transfer') return;
      final memory = await _loadMemory();
      memory.unlearn(
        title: old.title,
        amountSatang: (old.amount * 100).round(),
        at: old.date,
      );
      memory.learn(
        title: title,
        amountSatang: (amount * 100).round(),
        isExpense: old.isExpense,
        at: date,
        category: category,
        payment: payment,
      );
      await SmartMemoryStore.save(memory);
    } catch (error) {
      debugPrint('Could not update the smart memory: $error');
    }
  }

  Future<void> _showAddTransactionSheet(BuildContext context,
      {TxKind kind = TxKind.expense}) async {
    final memory = await _loadMemory();
    if (!context.mounted) return;
    final references = <String>{
      for (final tx in _cachedAvailableTransactions)
        if (tx.referenceNumber.isNotEmpty) tx.referenceNumber.toUpperCase(),
    };
    showAddTransactionSheet(
      context,
      initialKind: kind,
      memory: memory,
      existingReferences: references,
      categories: [
        for (final name in _categoryIcons.keys)
          SheetOption(name, _iconOf(name), _colorOf(name)),
      ],
      payments: [
        for (final name in _paymentIcons.keys)
          SheetOption(name, _paymentIconOf(name), _paymentColorOf(name)),
      ],
      readSlip: !_supportsSlipOcr
          ? null
          : (request) async {
              final image = await _chooseSlipImage(context);
              if (image == null) return null;
              final result = await _readSlipImage(image);
              final bytes = await image.readAsBytes();
              final message = _slipReviewMessage(result);
              return SlipPrefill(
                title: result.title,
                amount: result.amount,
                reference: result.referenceNumber,
                imageBytes: bytes,
                date: _dateTimeFromSlip(
                  result,
                  request.current,
                  fallback: request.initial,
                  keepDate: request.dateEdited,
                  keepTime: request.timeEdited,
                ),
                message: message,
                rawText: result.rawText,
                isError: message.startsWith(T.get('slipOcrNoAmount')) ||
                    message.startsWith(T.get('slipOcrFailed')),
              );
            },
      onSave: (tx) async {
        final slipName = tx.slipImage == null
            ? null
            : await SlipImageStore.saveBytes(tx.slipImage!);
        // A date after today makes it a forward entry: hidden from the
        // dashboard (and its totals) until the user shows it.
        final future = TransactionModel.isFutureDay(tx.date);
        final ref = {
          ...TransactionModel.referenceFields(tx.reference),
          if (slipName != null) 'slipImage': slipName,
          if (future) 'hiddenFromDashboard': true,
        };
        if (future && mounted) {
          ScaffoldMessenger.of(this.context)
              .showSnackBar(SnackBar(content: Text(T.get('futureHiddenNote'))));
        }
        if (tx.kind == TxKind.transfer) {
          final from = tx.payment ?? '';
          final to = tx.toPayment ?? '';
          final transferId = 'tr_${DateTime.now().microsecondsSinceEpoch}';
          await _transactionsCollection.add({
            'title': tx.title.isNotEmpty
                ? tx.title
                : '${T.get('transferredOut')} $to',
            'amount': tx.amount,
            'date': tx.date.toIso8601String(),
            'isExpense': 1,
            'category': 'transfer',
            'paymentMethod': from,
            'transferId': transferId,
            ...ref,
          });
          await _transactionsCollection.add({
            'title': tx.title.isNotEmpty
                ? tx.title
                : '${T.get('transferredIn')} $from',
            'amount': tx.amount,
            'date': tx.date.toIso8601String(),
            'isExpense': 0,
            'category': 'transfer',
            'paymentMethod': to,
            'transferId': transferId,
            ...ref,
          });
          return;
        }
        await _transactionsCollection.add({
          'title': tx.title,
          'amount': tx.amount,
          'date': tx.date.toIso8601String(),
          'isExpense': tx.kind == TxKind.expense ? 1 : 0,
          'category': tx.category,
          'paymentMethod': tx.payment,
          ...ref,
        });
      },
    );
  }

  /// The list rules (filter, search, sort, group) live in
  /// [TransactionListQuery]; this is the screen's current selection.
  TransactionListQuery get _query => TransactionListQuery(
        types: _selectedTypes,
        categories: _selectedCategories,
        categoryFilterActive: _categoryFilterActive,
        payments: _selectedPayments,
        paymentFilterActive: _paymentFilterActive,
        search: _searchQuery,
        sortOrder: _sortOrder,
        groupType: _groupType,
        locale: languageNotifier.value == 'th' ? 'th' : 'en',
        knownCategories: _categoryIcons.keys.toSet(),
        knownPayments: _paymentIcons.keys.toSet(),
      );

  List<TransactionModel> _filterAndSort(
    List<TransactionModel> transactions, {
    String? paymentScope,
  }) =>
      _query.filterAndSort(transactions, paymentScope: paymentScope);

  List<dynamic> _buildListItems(List<TransactionModel> transactions) =>
      _query.buildItems(transactions);

  Widget _buildPieChart(
    List<TransactionModel> transactions, {
    required double selectedNet,
    bool byAccount = false,
    String? scopeName,
    bool? showsExpense,
    List<TransactionModel> accountTransactions = const [],
    List<TransactionModel> hiddenTransactions = const [],
  }) {
    final sideColor = showsExpense == null
        ? null
        : (showsExpense ? _expenseColor : _incomeColor);
    // The main page charts every account; a single account charts its
    // categories.
    Color colorOf(String key) => byAccount
        ? _paymentColorOf(key)
        : key.startsWith(_accountSlicePrefix)
            ? _paymentColorOf(_sliceLabel(key))
            : _colorOf(key);
    IconData iconOf(String key) => byAccount
        ? _paymentIconOf(key)
        : key.startsWith(_accountSlicePrefix)
            ? _paymentIconOf(_sliceLabel(key))
            : _iconOf(key);
    // Main page: every account at its current balance (a negative balance
    // is drawn at its size, and shown with its sign).
    final Map<String, double> signedBalances = {};
    final Map<String, double> categoryTotals = {};
    if (byAccount) {
      for (final tx in accountTransactions) {
        signedBalances[tx.paymentMethod] =
            (signedBalances[tx.paymentMethod] ?? 0.0) +
                (tx.isExpense ? -tx.amount : tx.amount);
      }
      // Slices follow the order the user arranged the accounts in; names
      // that are not accounts keep their place after them.
      final order = _paymentIcons.keys.toList();
      final entries = signedBalances.entries.toList()
        ..sort((a, b) {
          final ia = order.indexOf(a.key), ib = order.indexOf(b.key);
          return (ia < 0 ? order.length : ia)
              .compareTo(ib < 0 ? order.length : ib);
        });
      for (final entry in entries) {
        if (entry.value != 0) categoryTotals[entry.key] = entry.value.abs();
      }
    } else {
      for (final tx in transactions) {
        final key = _sliceKeyOf(tx);
        categoryTotals[key] = (categoryTotals[key] ?? 0.0) + tx.amount;
      }
    }
    // Hidden entries: one faded piece per account (main page) or per
    // category, after the visible slices, pulled out of the ring.
    final Map<String, double> hiddenTotals = {};
    if (byAccount) {
      final Map<String, double> signed = {};
      for (final tx in hiddenTransactions) {
        signed[tx.paymentMethod] = (signed[tx.paymentMethod] ?? 0.0) +
            (tx.isExpense ? -tx.amount : tx.amount);
      }
      for (final entry in signed.entries) {
        if (entry.value != 0) hiddenTotals[entry.key] = entry.value.abs();
      }
    } else {
      for (final tx in hiddenTransactions) {
        final key = _sliceKeyOf(tx);
        hiddenTotals[key] = (hiddenTotals[key] ?? 0.0) + tx.amount;
      }
      hiddenTotals.removeWhere((_, v) => v <= 0);
    }
    // A tiny hidden amount still gets a piece wide enough to see and to
    // carry its icon.
    final visibleSum = categoryTotals.values.fold(0.0, (a, b) => a + b);
    hiddenTotals.updateAll((_, v) => math.max(v, visibleSum * 0.05));
    // Full amounts (8,214.50), never abbreviated (8.2K).
    final fullAmount =
        NumberFormat('#,##0.00', languageNotifier.value == 'th' ? 'th' : 'en');
    final totalSum = categoryTotals.values.fold(0.0, (a, b) => a + b);
    final hiddenSum = hiddenTotals.values.fold(0.0, (a, b) => a + b);
    // The ring is shared by both: angles come from the combined total, the
    // labels and the centre keep using the visible total only.
    final ringSum = totalSum + hiddenSum;
    final ringTotals = <String, double>{
      ...categoryTotals,
      for (final entry in hiddenTotals.entries)
        '$_hiddenSlicePrefix${entry.key}': entry.value,
    };
    final selectedCategory = categoryTotals.containsKey(_selectedChartCategory)
        ? _selectedChartCategory
        : null;
    final selectedTotal =
        selectedCategory == null ? null : categoryTotals[selectedCategory];
    final selectedPercentage = selectedTotal == null || totalSum == 0
        ? 0.0
        : selectedTotal / totalSum * 100;

    final sections = categoryTotals.entries.map((entry) {
      final percentage = totalSum > 0 ? (entry.value / totalSum * 100) : 0.0;
      final isSelected = entry.key == selectedCategory;
      final isDimmed = selectedCategory != null && !isSelected;
      // The label must fit inside its slice: arc length at the badge's
      // radius (centre hole 54 + half the ring) is what is available.
      final sliceRadius = isSelected ? 72.0 : 65.0;
      final share = ringSum > 0 ? entry.value / ringSum : 0.0;
      final arcWidth = 2 * 3.141592653589793 * (54 + sliceRadius / 2) * share;
      final showLabel = arcWidth >= (byAccount ? 46 : 26);
      return PieChartSectionData(
        color: colorOf(entry.key).withValues(alpha: isDimmed ? 0.2 : 1),
        value: entry.value,
        title: '',
        radius: isSelected ? 72 : 65,
        badgeWidget: (selectedCategory == null && percentage >= 6.0) ||
                (isSelected && percentage >= 6.0)
            ? Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(iconOf(entry.key),
                      color: Readable.inkOn(colorOf(entry.key)), size: 18),
                  const SizedBox(height: 2),
                  if (showLabel)
                    SizedBox(
                      // Never wider than the ring itself (65).
                      width: (arcWidth - 8).clamp(0.0, 60.0),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                            byAccount
                                ? fullAmount
                                    .format(signedBalances[entry.key] ?? 0)
                                : '${percentage.toStringAsFixed(0)}%',
                            style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Readable.inkOn(colorOf(entry.key)))),
                      ),
                    ),
                ],
              )
            : const SizedBox.shrink(),
        badgePositionPercentageOffset: 0.5,
      );
    }).toList();
    // Room in the ring for the hidden pieces, which the overlay draws.
    if (totalSum > 0) {
      for (final value in hiddenTotals.values) {
        sections.add(PieChartSectionData(
            color: Colors.transparent, value: value, title: '', radius: 65));
      }
    }
    final hiddenSections = <PieChartSectionData>[];
    Offset hiddenShift = Offset.zero;
    if (totalSum > 0 && hiddenSum > 0) {
      for (final value in categoryTotals.values) {
        hiddenSections.add(PieChartSectionData(
            color: Colors.transparent, value: value, title: '', radius: 65));
      }
      for (final entry in hiddenTotals.entries) {
        final share = entry.value / ringSum;
        final arcWidth = 2 * math.pi * (54 + 30) * share;
        hiddenSections.add(PieChartSectionData(
          color: colorOf(entry.key)
              .withValues(alpha: selectedCategory == null ? 0.38 : 0.15),
          value: entry.value,
          title: '',
          radius: 60,
          borderSide: BorderSide(
              color: colorOf(entry.key)
                  .withValues(alpha: selectedCategory == null ? 0.7 : 0.25),
              width: 1),
          badgeWidget: selectedCategory == null && arcWidth >= 22
              ? Icon(Icons.visibility_off_rounded,
                  size: 16, color: colorOf(entry.key))
              : const SizedBox.shrink(),
          badgePositionPercentageOffset: 0.5,
        ));
      }
      // The hidden pieces sit together at the end of the ring and move out
      // along the middle of their arc, so they read as split off.
      final mid = (totalSum + hiddenSum / 2) / ringSum * 2 * math.pi;
      hiddenShift = Offset(math.cos(mid), math.sin(mid)) * 9;
    }
    if (totalSum <= 0) {
      sections.clear();
      // Nothing in this period: the ring is the account's colour and the
      // centre keeps showing the remaining balance.
      sections.add(
        PieChartSectionData(
          color: sideColor != null
              ? sideColor.withValues(alpha: .25)
              : !byAccount &&
                      scopeName != null &&
                      accountTransactions.isNotEmpty
                  ? _paymentColorOf(scopeName).withValues(alpha: .35)
                  : Theme.of(context).colorScheme.surfaceContainerHighest,
          value: 1,
          title: '',
          radius: 65,
        ),
      );
    }

    final locale = languageNotifier.value == 'th' ? 'th' : 'en';
    final quiet = Theme.of(context).colorScheme.onSurfaceVariant;
    // What the ring shows, in words, for screen readers.
    final spoken = [
      T.get(byAccount ? 'chartByAccount' : 'chartByCategory'),
      for (final entry in categoryTotals.entries)
        '${entry.key == 'transfer' ? T.get('transfer') : shownName(_sliceLabel(entry.key))} '
            '${byAccount ? '฿${fullAmount.format(signedBalances[entry.key] ?? 0)}' : '${(totalSum > 0 ? entry.value / totalSum * 100 : 0).toStringAsFixed(0)}%'}',
    ].join(', ');
    final centerContent = _selectedTransactionIds.isNotEmpty
        ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ScrambleText(
                T.get('selectedNet'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: quiet),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  NumberFormat.currency(
                    locale: locale,
                    symbol: '฿',
                    decimalDigits: 2,
                  ).format(selectedNet),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          )
        : selectedCategory == null
            ? (sideColor != null
                // Only income or only expense: that side's total.
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                          showsExpense!
                              ? Icons.north_east_rounded
                              : Icons.south_west_rounded,
                          size: 16,
                          color: sideColor),
                      const SizedBox(height: 2),
                      Text(
                        T.get(showsExpense ? 'totalExpense' : 'totalIncome'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: quiet),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          NumberFormat.currency(
                            locale: locale,
                            symbol: '฿',
                            decimalDigits: 2,
                          ).format(totalSum),
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: sideColor),
                        ),
                      ),
                    ],
                  )
                : byAccount
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            T.get('allAccounts'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: quiet),
                          ),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              NumberFormat.currency(
                                locale: locale,
                                symbol: '฿',
                                decimalDigits: 2,
                              ).format(signedBalances.values
                                  .fold<double>(0, (a, b) => a + b)),
                              style: const TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      )
                    // One account: its name and its balance in the middle.
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            shownName(scopeName ?? ''),
                            maxLines: 2,
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: quiet),
                          ),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              NumberFormat.currency(
                                locale: locale,
                                symbol: '฿',
                                decimalDigits: 2,
                              ).format(accountTransactions.fold<double>(
                                  0,
                                  (t, tx) =>
                                      t +
                                      (tx.isExpense ? -tx.amount : tx.amount))),
                              style: const TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ))
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(iconOf(selectedCategory),
                      size: 16, color: colorOf(selectedCategory)),
                  const SizedBox(height: 2),
                  Text(
                    selectedCategory == 'transfer'
                        ? T.get('transfer')
                        : shownName(_sliceLabel(selectedCategory)),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${NumberFormat.currency(
                        locale: locale,
                        symbol: '฿',
                        decimalDigits: 2,
                      ).format(byAccount ? signedBalances[selectedCategory] : selectedTotal)} · ${selectedPercentage.toStringAsFixed(1)}%',
                      style: TextStyle(fontSize: 11, color: quiet),
                    ),
                  ),
                ],
              );

    return Column(
      children: [
        // The same square as the splash's chart, so the hand-over between the
        // two is a plain cross-fade in place (no stretching), and a Material
        // so the centre text never gets the yellow "no Material" underline
        // while it flies.
        Center(
          // The tour rings the pie itself, not the full-width row it sits in.
          child: KeyedSubtree(
            key: _tourChartKey,
            child: Hero(
              tag: 'keepTangDashboardPieChart',
              child: Material(
                type: MaterialType.transparency,
                child: SizedBox.square(
                  dimension: 220,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: Semantics(
                            image: true,
                            label: spoken,
                            child: const SizedBox.expand()),
                      ),
                      _sweep(GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        // Pointing at a slice needs eyes; the ring is
                        // read out as a whole instead.
                        excludeFromSemantics: true,
                        onTapUp: (details) {
                          final category = _pieCategoryAt(
                              details.localPosition,
                              const Size.square(220),
                              totalSum > 0 ? ringTotals : categoryTotals,
                              selectedCategory);
                          if (category == null ||
                              category.startsWith(_hiddenSlicePrefix)) {
                            return;
                          }
                          final focusedCategoryAtPointerDown =
                              _focusedCategoryAtPointerDown;
                          _focusedCategoryAtPointerDown = null;
                          setState(() {
                            _selectedChartCategory =
                                focusedCategoryAtPointerDown == category
                                    ? null
                                    : category;
                          });
                        },
                        child: PieChart(
                          PieChartData(
                            sectionsSpace: 2,
                            centerSpaceRadius: 54,
                            sections: sections,
                            // fl_chart's own touch handling claims every drag
                            // that starts on the ring, which stopped the page
                            // from scrolling; taps are read by the
                            // GestureDetector around the chart instead.
                            pieTouchData: PieTouchData(enabled: false),
                          ),
                          duration: const Duration(milliseconds: 360),
                          curve: Curves.easeInOutCubic,
                        ),
                      )),
                      if (hiddenSections.isNotEmpty)
                        _sweep(IgnorePointer(
                          child: TweenAnimationBuilder<Offset>(
                            tween: Tween(end: hiddenShift),
                            duration: const Duration(milliseconds: 360),
                            curve: Curves.easeInOutCubic,
                            builder: (context, shift, child) =>
                                Transform.translate(
                                    offset: shift, child: child),
                            child: PieChart(
                              PieChartData(
                                sectionsSpace: 2,
                                centerSpaceRadius: 54,
                                sections: hiddenSections,
                                pieTouchData: PieTouchData(enabled: false),
                              ),
                              duration: const Duration(milliseconds: 360),
                              curve: Curves.easeInOutCubic,
                            ),
                          ),
                        )),
                      IgnorePointer(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          transitionBuilder: (child, animation) =>
                              FadeTransition(
                            opacity: animation,
                            child: ScaleTransition(
                              scale: Tween<double>(begin: 0.92, end: 1).animate(
                                CurvedAnimation(
                                  parent: animation,
                                  curve: Curves.easeOutCubic,
                                ),
                              ),
                              child: child,
                            ),
                          ),
                          child: SizedBox(
                            key: ValueKey<String>(
                              _selectedTransactionIds.isNotEmpty
                                  ? 'selected-net'
                                  : '${byAccount ? 'account' : 'category'}-${showsExpense ?? 'both'}-${selectedCategory ?? 'all'}',
                            ),
                            width: 92,
                            child: centerContent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _sweep(Widget ring) => AnimatedBuilder(
        animation: _ringAnim,
        child: ring,
        builder: (context, child) => ClipPath(
          clipper:
              _SweepClipper(Curves.easeInOutCubic.transform(_ringAnim.value)),
          child: child,
        ),
      );

  /// Marks the ring keys of hidden pieces, which no category name starts with.
  static const _hiddenSlicePrefix = '\u0000hidden:';

  /// Marks a slice of one account's pie that holds its transfers with
  /// another of the user's accounts (named and coloured after that account).
  static const _accountSlicePrefix = '\u0001account:';

  /// The other account of a transfer leg, or null when it is not known.
  String? _transferCounterpart(TransactionModel tx) {
    if (tx.transferId.isEmpty) {
      // Older transfers have no link to their other leg; their title names
      // the other account ("รับโอนจาก Make"). The longest name wins, so
      // "KBank Plus" is not read as "KBank".
      final names = _paymentIcons.keys
          .where((name) => name.isNotEmpty && name != tx.paymentMethod)
          .toList()
        ..sort((a, b) => b.length.compareTo(a.length));
      for (final name in names) {
        if (tx.title.contains(name)) return name;
      }
      return null;
    }
    final source = _cachedAvailableTransactions;
    if (!identical(_transferLegsSource, source)) {
      _transferLegsSource = source;
      _transferLegs = {};
      for (final t in source) {
        if (t.transferId.isEmpty) continue;
        _transferLegs.putIfAbsent(t.transferId, () => []).add(t.paymentMethod);
      }
    }
    final legs = _transferLegs[tx.transferId] ?? const [];
    for (final name in legs) {
      if (name != tx.paymentMethod) return name;
    }
    return null;
  }

  /// The slice an entry belongs to on one account's pie: its category, or
  /// for a transfer the other account.
  String _sliceKeyOf(TransactionModel tx) {
    if (tx.category == 'transfer') {
      final other = _transferCounterpart(tx);
      if (other != null) return '$_accountSlicePrefix$other';
    }
    return tx.category;
  }

  String _sliceLabel(String key) => key.startsWith(_accountSlicePrefix)
      ? key.substring(_accountSlicePrefix.length)
      : key;

  Future<void> _handleBack() async {
    // Picking entries: back ends the picking first.
    if (_selectedTransactionIds.isNotEmpty) {
      setState(_selectedTransactionIds.clear);
      return;
    }
    final scroll = _dashboardScrollController;
    if (scroll.hasClients && scroll.offset > 0) {
      _lastBackPress = null;
      await scroll.animateTo(0,
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic);
      return;
    }
    final now = DateTime.now();
    final last = _lastBackPress;
    if (last != null && now.difference(last) < const Duration(seconds: 2)) {
      await SystemNavigator.pop();
      return;
    }
    _lastBackPress = now;
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(T.get('pressBackAgainToExit')),
        duration: const Duration(seconds: 2),
      ));
  }

  /// Which slice of the 220 x 220 pie lies under [pos], or null for the
  /// hole and the corners. Slices start at 3 o'clock and run clockwise,
  /// sized by their share of the total (as fl_chart draws them).
  String? _pieCategoryAt(
      Offset pos, Size size, Map<String, double> totals, String? selected) {
    final total = totals.values.fold(0.0, (a, b) => a + b);
    if (total <= 0) return null;
    final d = pos - size.center(Offset.zero);
    final r = d.distance;
    if (r < 54) return null;
    var angle = math.atan2(d.dy, d.dx) * 180 / math.pi;
    if (angle < 0) angle += 360;
    var start = 0.0;
    for (final e in totals.entries) {
      final sweep = e.value / total * 360;
      if (angle >= start && angle < start + sweep) {
        final outer = 54 + (e.key == selected ? 72 : 65);
        return r <= outer + 6 ? e.key : null;
      }
      start += sweep;
    }
    return null;
  }

  Widget _buildGroupHeaderWidget(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 22, right: 16, top: 18, bottom: 6),
      child: Row(children: [
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary,
              borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text,
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: Theme.of(context).colorScheme.onSurface)),
        ),
      ]),
    );
  }

  void _handleDelete(TransactionModel tx) {
    final previousUndo = _undoTransaction;
    _undoTimer?.cancel();

    setState(() {
      _pendingDeleteIds.add(tx.id);
      _undoTransaction = tx;
    });

    if (previousUndo != null) {
      unawaited(_finalizePendingDeletion(previousUndo));
    }

    _undoTimer = Timer(const Duration(seconds: 5), () {
      if (_undoTransaction?.id == tx.id) {
        unawaited(_finalizePendingDeletion(tx));
      }
    });
  }

  void _undoPendingDeletion() {
    final tx = _undoTransaction;
    if (tx == null) return;

    _undoTimer?.cancel();
    _undoTimer = null;
    setState(() {
      _undoTransaction = null;
      _pendingDeleteIds.remove(tx.id);
      _cachedPendingDeleteKey = null;
    });
  }

  Future<void> _finalizePendingDeletion(TransactionModel tx) async {
    if (!_pendingDeleteIds.contains(tx.id) ||
        !_finalizingDeleteIds.add(tx.id)) {
      return;
    }

    if (_undoTransaction?.id == tx.id) {
      _undoTimer?.cancel();
      _undoTimer = null;
      if (mounted) {
        setState(() => _undoTransaction = null);
      }
    }

    try {
      await _transactionsCollection
          .doc(tx.id)
          .update({'deletedAt': FieldValue.serverTimestamp()});
      if (!mounted) return;

      setState(() {
        _committedDeleteIds.add(tx.id);
        _failedDeleteIds.remove(tx.id);
        _reconcilePendingDeletes(_cachedSnapshot);
        _cachedPendingDeleteKey = null;
      });
    } catch (error) {
      debugPrint('Unable to delete transaction ${tx.id}: $error');
      if (!mounted) return;

      setState(() {
        _committedDeleteIds.remove(tx.id);
        _failedDeleteIds.add(tx.id);
        _reconcilePendingDeletes(_cachedSnapshot);
        _cachedPendingDeleteKey = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: ScrambleText(T.get('saveError'))),
      );
    } finally {
      _finalizingDeleteIds.remove(tx.id);
    }
  }

  void _reconcilePendingDeletes(QuerySnapshot? snapshot) {
    if (snapshot == null) return;

    final docsById = {for (final doc in snapshot.docs) doc.id: doc};
    final releasedIds = <String>{};

    for (final id in _committedDeleteIds) {
      final doc = docsById[id];
      final isDeleted = doc == null ||
          (doc.data() as Map<String, dynamic>)['deletedAt'] != null;
      if (isDeleted) releasedIds.add(id);
    }

    for (final id in _failedDeleteIds) {
      final doc = docsById[id];
      final isRestored = doc == null ||
          (doc.data() as Map<String, dynamic>)['deletedAt'] == null;
      if (isRestored) releasedIds.add(id);
    }

    _committedDeleteIds.removeAll(releasedIds);
    _failedDeleteIds.removeAll(releasedIds);
    _pendingDeleteIds.removeAll(releasedIds);
  }

  Widget _buildUndoNotice(TransactionModel tx) {
    final theme = Theme.of(context);
    final maxWidth =
        (MediaQuery.sizeOf(context).width - 32).clamp(0.0, 360.0).toDouble();

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Material(
        elevation: 6,
        color: theme.colorScheme.inverseSurface,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.delete_outline_rounded,
                color: theme.colorScheme.onInverseSurface,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${T.get('deleted')} ${tx.title}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: theme.colorScheme.onInverseSurface,
                    fontSize: 13,
                  ),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                    foregroundColor: theme.colorScheme.inversePrimary),
                onPressed: _undoPendingDeletion,
                child: ScrambleText(T.get('undo')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _hideTransactionFromDashboard(
      BuildContext context, TransactionModel tx,
      {required bool hidden}) async {
    try {
      await _transactionsCollection.doc(tx.id).update({
        'hiddenFromDashboard': hidden,
        // When it was hidden decides whether the account's typed balance
        // already left it out (see BalanceFillService).
        'hiddenAt':
            hidden ? DateTime.now().toIso8601String() : FieldValue.delete(),
      });
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: ScrambleText(T.get('saveError'))),
      );
    }
  }

  Future<bool?> _confirmDelete(BuildContext context) => showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: ScrambleText(T.get('deleteConfirmTitle')),
          content: ScrambleText(T.get('deleteConfirmContent')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: ScrambleText(T.get('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: ScrambleText(T.get('moveToTrash')),
            ),
          ],
        ),
      );

  Widget _buildTransactionItem(BuildContext context, TransactionModel tx) {
    final locale = languageNotifier.value == 'th' ? 'th' : 'en';
    final formattedAmount = NumberFormat('#,##0.00', locale).format(tx.amount);
    final formattedDate =
        DateFormat('dd/MM/yyyy HH:mm', locale).format(tx.date);
    final amountColor = tx.isExpense ? _expenseColor : _incomeColor;

    final isCategoryValid =
        _categoryIcons.containsKey(tx.category) || tx.category == 'transfer';
    final isPaymentValid = _paymentIcons.containsKey(tx.paymentMethod);

    final categoryColor = isCategoryValid ? _colorOf(tx.category) : Colors.red;
    final categoryIcon =
        isCategoryValid ? _iconOf(tx.category) : Icons.help_outline_rounded;
    final paymentIcon = isPaymentValid
        ? _paymentIconOf(tx.paymentMethod)
        : Icons.help_outline_rounded;
    final paymentColor =
        isPaymentValid ? _paymentColorOf(tx.paymentMethod) : Colors.red;
    final isSelected = _selectedTransactionIds.contains(tx.id);
    final isHidden = tx.hiddenFromDashboard;
    final isSelecting = _selectedTransactionIds.isNotEmpty;
    final colors = Theme.of(context).colorScheme;
    final mutedColor = colors.onSurfaceVariant.withValues(alpha: 0.85);

    // The carried-balance entry is worked out by the app from the balance
    // the user typed, so it is split (as its badge says), never swiped away,
    // hidden or picked for a bulk delete: it would only be put back.
    final isFill = tx.isBalanceFill;
    return Dismissible(
      key: ValueKey(tx.id),
      direction: isSelecting || isFill
          ? DismissDirection.none
          : DismissDirection.horizontal,
      background: Container(
        color: colors.surfaceContainerHighest,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 20),
        child: Row(
          children: [
            Icon(
              isHidden
                  ? Icons.visibility_rounded
                  : Icons.visibility_off_rounded,
              color: colors.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            ScrambleText(
                T.get(isHidden ? 'showOnDashboard' : 'hideFromDashboard'),
                style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w600)),
          ],
        ),
      ),
      secondaryBackground: Container(
        color: Colors.red,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            const Icon(Icons.delete_rounded, color: Colors.white),
            const SizedBox(width: 8),
            ScrambleText(T.get('delete'),
                style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          await _hideTransactionFromDashboard(
            context,
            tx,
            hidden: !isHidden,
          );
          return false;
        }
        return await _confirmDelete(context) ?? false;
      },
      onDismissed: (_) => _handleDelete(tx),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onLongPress: isFill ? null : () => _toggleTransactionSelection(tx),
        // A mouse has no long press worth waiting for.
        onSecondaryTap: isFill ? null : () => _toggleTransactionSelection(tx),
        onTap: () {
          if (isSelecting) {
            if (!isFill) _toggleTransactionSelection(tx);
          } else if (isFill) {
            _showSplitSheet(tx);
          } else {
            _showEditDialog(tx);
          }
        },
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
          decoration: BoxDecoration(
            color: isHidden
                ? colors.surfaceContainerHighest.withValues(alpha: 0.72)
                : (isSelected
                    ? colors.primaryContainer
                    : Theme.of(context).cardColor),
            borderRadius: BorderRadius.circular(20),
            border: isSelected
                ? Border.all(color: colors.primary.withValues(alpha: 0.6))
                : null,
            // A soft, low shadow: the cards float a little off the page.
            boxShadow: isHidden
                ? null
                : [
                    BoxShadow(
                      color: (Theme.of(context).brightness == Brightness.dark
                              ? Colors.black
                              : categoryColor)
                          .withValues(
                              alpha: Theme.of(context).brightness ==
                                      Brightness.dark
                                  ? .35
                                  : .10),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListTile(
                contentPadding: const EdgeInsets.fromLTRB(14, 6, 16, 6),
                leading: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(15),
                    color: isSelected && !isHidden
                        ? colors.primary
                        : (isHidden ? mutedColor : categoryColor)
                            .withValues(alpha: isHidden ? 0.16 : 0.14),
                  ),
                  child: Icon(
                    isSelected && !isHidden
                        ? Icons.check_rounded
                        : categoryIcon,
                    color: isHidden
                        ? mutedColor
                        : (isSelected ? colors.onPrimary : categoryColor),
                  ),
                ),
                title: Text(
                  tx.title,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isHidden ? mutedColor : null,
                  ),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(formattedDate,
                        style: isHidden ? TextStyle(color: mutedColor) : null),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(categoryIcon,
                            size: 14,
                            color: isHidden ? mutedColor : categoryColor),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            tx.category == 'transfer'
                                ? T.get('transfer')
                                : shownName(tx.category),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 12,
                                color: isHidden
                                    ? mutedColor
                                    : colors.onSurfaceVariant,
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                        const Text(' • '),
                        Icon(paymentIcon,
                            size: 14,
                            color: isHidden ? mutedColor : paymentColor),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            shownName(tx.paymentMethod),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 12,
                                color: isHidden
                                    ? mutedColor
                                    : colors.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                    if (tx.isBalanceFill)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Row(children: [
                          Icon(Icons.auto_awesome_rounded,
                              size: 13, color: colors.primary),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(T.get('balanceFillBadge'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: colors.primary)),
                          ),
                        ]),
                      ),
                  ],
                ),
                trailing: Text(
                  '${tx.isExpense ? '-' : '+'}฿$formattedAmount',
                  style: TextStyle(
                      color: isHidden ? mutedColor : amountColor,
                      fontWeight: FontWeight.w800,
                      fontSize: 16),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContent(
    List<TransactionModel> allTransactions, {
    String? paymentScope,
    required Widget paymentSelector,
    double? profileBalance,
    double topInset = 0,
  }) {
    if (!_tourCheckedOnce) {
      _tourCheckedOnce = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _queueTour());
    }
    final isSelecting = _selectedTransactionIds.isNotEmpty;
    if (!identical(_cachedAccountSource, allTransactions) ||
        _cachedAccountScope != paymentScope) {
      _cachedAccountSource = allTransactions;
      _cachedAccountScope = paymentScope;
      _cachedAccountTransactions = paymentScope == null
          ? allTransactions.where((tx) => !tx.hiddenFromDashboard).toList()
          : allTransactions
              .where((tx) =>
                  tx.paymentMethod == paymentScope && !tx.hiddenFromDashboard)
              .toList();
      _cachedHiddenAccountTransactions = allTransactions
          .where((tx) =>
              tx.hiddenFromDashboard &&
              (paymentScope == null || tx.paymentMethod == paymentScope))
          .toList();
    }
    final accountTransactions = _cachedAccountTransactions;

    final typeKey = _selectedTypes.toList()..sort();
    final categoryKey = _selectedCategories.toList()..sort();
    final paymentKey = _selectedPayments.toList()..sort();
    final visibleKey = jsonEncode([
      paymentScope,
      _pieShowsExpense,
      _sortOrder,
      _groupType,
      typeKey,
      _categoryFilterActive,
      categoryKey,
      _paymentFilterActive,
      paymentKey,
      _searchQuery.toLowerCase(),
      languageNotifier.value,
      _categoryIcons.length,
      _paymentIcons.length,
    ]);
    final changeKey = jsonEncode([
      paymentScope,
      _sortOrder,
      _groupType,
      typeKey,
      _categoryFilterActive,
      categoryKey,
      _paymentFilterActive,
      paymentKey,
    ]);
    if (_lastChangeKey != null && _lastChangeKey != changeKey) {
      if (_skipNextChange) {
        _skipNextChange = false;
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _playChange();
        });
      }
    }
    if (_lastChangeKey == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _playRing();
      });
    }
    _lastChangeKey = changeKey;
    if (!identical(_cachedVisibleSource, allTransactions) ||
        _cachedVisibleKey != visibleKey) {
      _cachedVisibleSource = allTransactions;
      _cachedVisibleKey = visibleKey;
      _cachedVisibleTransactions =
          _filterAndSort(allTransactions, paymentScope: paymentScope);
      // A tapped income or expense total also narrows the list to the
      // entries that total counts (transfers leave the all-accounts total).
      final side = _pieShowsExpense;
      _cachedVisibleListItems = _buildListItems(side == null
          ? _cachedVisibleTransactions
          : _cachedVisibleTransactions
              .where((tx) =>
                  tx.isExpense == side &&
                  (paymentScope != null || tx.category != 'transfer'))
              .toList());
      // The totals follow the list's filters and its grouping: not grouped =
      // everything in the list; grouped = the latest group (day, week, month
      // or year) of it. Entries hidden from the dashboard are not counted.
      final shown = _cachedVisibleTransactions
          .where((tx) => !tx.hiddenFromDashboard)
          .toList();
      final hidden = _cachedVisibleTransactions
          .where((tx) => tx.hiddenFromDashboard)
          .toList();
      if (_groupType == 'none' || shown.isEmpty) {
        _cachedFilteredScopeTransactions = shown;
        _cachedHiddenScopeTransactions = _groupType == 'none' ? hidden : [];
        _totalsCaption = T.get('totalsAll');
      } else {
        var latest = shown.first;
        for (final tx in shown) {
          if (tx.date.isAfter(latest.date)) latest = tx;
        }
        final key = _query.groupKey(latest);
        _cachedFilteredScopeTransactions =
            shown.where((tx) => _query.groupKey(tx) == key).toList();
        _cachedHiddenScopeTransactions =
            hidden.where((tx) => _query.groupKey(tx) == key).toList();
        _totalsCaption = _query.groupHeader(key);
      }
    }
    final filteredScopeTransactions = _cachedFilteredScopeTransactions;
    final selectedTransactions = _selectedTransactionIds
        .map((id) => _cachedTransactionsById[id])
        .whereType<TransactionModel>()
        .where((tx) => !tx.hiddenFromDashboard)
        .where((tx) => paymentScope == null || tx.paymentMethod == paymentScope)
        .toList();
    final allFilteredTx =
        isSelecting ? selectedTransactions : filteredScopeTransactions;
    // All accounts: a transfer is money moving between your own accounts, so
    // both of its legs cancel and are left out. One account: its transfer
    // legs are real money in or out of that account, so they count (a
    // transfer out as expense, a transfer in as income).
    final filteredForStats = paymentScope == null
        ? allFilteredTx.where((tx) => tx.category != 'transfer').toList()
        : allFilteredTx;

    final totalIncome = filteredForStats
        .where((tx) => !tx.isExpense)
        .fold(0.0, (total, tx) => total + tx.amount);
    final totalExpense = filteredForStats
        .where((tx) => tx.isExpense)
        .fold(0.0, (total, tx) => total + tx.amount);

    final selectedNet = selectedTransactions.fold<double>(
      0,
      (total, tx) => total + (tx.isExpense ? -tx.amount : tx.amount),
    );

    // Keep the full filtered list visible during selection so more rows can be
    // tapped and added; only the dashboard totals are based on selected rows.
    final listItems = _cachedVisibleListItems;

    return CustomScrollView(
      controller: _dashboardScrollController,
      // The profile header is part of the scroll content, so the page moves
      // exactly as far as the finger does (nothing collapses mid-drag).
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(child: SizedBox(height: topInset)),
        SliverToBoxAdapter(
            child: KeyedSubtree(
          key: _tourBalanceKey,
          child: _buildUserProfileHeader(
              currentBalance: profileBalance,
              trailing: paymentSelector,
              paymentScope: paymentScope),
        )),
        SliverToBoxAdapter(
          child: Column(
            children: [
              // No fade or rise here: the ring animates itself.
              _buildAccountOverview(
                paymentScope: paymentScope,
                accountTransactions:
                    isSelecting ? selectedTransactions : accountTransactions,
                chartTransactions: filteredForStats,
                hiddenChartTransactions: isSelecting
                    ? const []
                    : paymentScope == null
                        ? _cachedHiddenScopeTransactions
                            .where((tx) => tx.category != 'transfer')
                            .toList()
                        : _cachedHiddenScopeTransactions,
                hiddenAccountTransactions:
                    isSelecting ? const [] : _cachedHiddenAccountTransactions,
                income: totalIncome,
                expense: totalExpense,
                selectedNet: isSelecting ? selectedNet : 0,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    ScrambleText(T.get('history'),
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              KeyedSubtree(key: _tourFiltersKey, child: _buildFilterBar()),
              const SizedBox(height: 8),
              _buildSearchField(),
              const SizedBox(height: 8),
            ],
          ),
        ),
        listItems.isEmpty
            ? SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                    child: accountTransactions.isEmpty
                        ? StateMessage(
                            kind: StateKind.empty,
                            icon: Icons.receipt_long_rounded,
                            title: T.get('noData'),
                            message: T.get('noDataHint'),
                          )
                        : StateMessage(
                            kind: StateKind.empty,
                            icon: Icons.filter_alt_off_rounded,
                            title: T.get('noMatch'),
                            message: T.get('noMatchHint'),
                          )),
              )
            : SliverFadeTransition(
                opacity: _changeFade,
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final item = listItems[index];
                      if (item is String) return _buildGroupHeaderWidget(item);
                      return _buildTransactionItem(
                          context, item as TransactionModel);
                    },
                    childCount: listItems.length,
                  ),
                ),
              ),
        // Room for the two floating buttons (and the undo notice), so the last
        // transactions can be scrolled clear of them and of the system bar.
        SliverToBoxAdapter(
          child: SizedBox(height: 190 + MediaQuery.paddingOf(context).bottom),
        ),
      ],
    );
  }

  /// The small account button beside the profile: shows the chosen account's
  /// icon; tapping it opens the account cards.
  Widget _buildPaymentPageSelector(List<String> payments) {
    final selectedIndex =
        _selectedPaymentPage.clamp(0, payments.length).toInt();
    final colors = Theme.of(context).colorScheme;
    final all = selectedIndex == 0;
    final name = all ? T.get('allAccounts') : payments[selectedIndex - 1];
    final icon = all
        ? Icons.account_balance_wallet_rounded
        : _paymentIconOf(payments[selectedIndex - 1]);
    final color = all ? colors.primary : _paymentColorOf(name);
    return Tooltip(
      message: name,
      child: Material(
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: colors.outlineVariant.withValues(alpha: .8)),
        ),
        child: InkWell(
          customBorder:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          onTap: _showAccountSwitcher,
          child: SizedBox(
            width: 58,
            height: 40,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 20, color: color),
                Icon(Icons.keyboard_arrow_down_rounded,
                    size: 18, color: colors.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Account cards: pick the account the page shows, and drag to rearrange.
  /// The order is saved, so the chart and the pages on the main page follow it
  /// at once. Every payment name can be moved ("unspecified" stays last).
  Future<void> _showAccountSwitcher() async {
    final accounts = await PaymentAccountStore.load();
    if (!mounted) return;
    const reserved = PaymentAccountStore.reservedName;
    var names = [
      for (final p in _paymentIcons.keys)
        if (p != reserved) p
    ];
    final colors = Theme.of(context).colorScheme;

    Future<void> choose(String? name, BuildContext sheetContext) async {
      final list = _paymentIcons.keys.toList();
      final index = name == null ? 0 : list.indexOf(name) + 1;
      _selectPaymentAccount(index,
          slideDirection: index >= _selectedPaymentPage ? 1 : -1);
      if (sheetContext.mounted) Navigator.pop(sheetContext);
    }

    await showSafeSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheet) {
          String? selectedName() {
            final list = _paymentIcons.keys.toList();
            return _selectedPaymentPage == 0 || list.isEmpty
                ? null
                : list[(_selectedPaymentPage - 1).clamp(0, list.length - 1)];
          }

          final locale = languageNotifier.value == 'th' ? 'th' : 'en';
          final money = NumberFormat.currency(
              locale: locale, symbol: '฿', decimalDigits: 2);
          final shown = _cachedAvailableTransactions
              .where((tx) => !tx.hiddenFromDashboard)
              .toList();
          double balanceOf(String? name) => shown
              .where((tx) => name == null || tx.paymentMethod == name)
              .fold<double>(
                  0, (t, tx) => t + (tx.isExpense ? -tx.amount : tx.amount));
          int countOf(String? name) => name == null
              ? shown.length
              : shown.where((tx) => tx.paymentMethod == name).length;

          Widget card(
            String? name,
            bool selected,
            VoidCallback onTap, {
            Widget? trailing,
          }) =>
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: AccountCreditCard(
                  name: name == null ? T.get('allAccounts') : shownName(name),
                  icon: name == null
                      ? Icons.account_balance_wallet_rounded
                      : _paymentIconOf(name),
                  color: name == null ? colors.primary : _paymentColorOf(name),
                  balanceLabel: money.format(balanceOf(name)),
                  caption: T.get('currentBalance'),
                  footnote: T.count('nEntries', countOf(name)),
                  selected: selected,
                  onTap: onTap,
                  trailing: trailing,
                ),
              );

          Future<void> persist(List<String> next, String? keepName) async {
            try {
              // Accounts keep the relative order they have in the new list.
              final reordered = [...accounts]..sort((a, b) =>
                  next.indexOf(a.name).compareTo(next.indexOf(b.name)));
              final sameAccountOrder = [
                for (var i = 0; i < accounts.length; i++)
                  accounts[i].id == reordered[i].id
              ].every((same) => same);
              if (!sameAccountOrder) {
                await PaymentAccountStore.saveAccounts(reordered);
                accounts
                  ..clear()
                  ..addAll(reordered);
              }
              await PaymentAccountStore.saveNameOrder(next);
              await _loadCustomSettings();
              if (!mounted) return;
              // The selection stays on the same account.
              final list = _paymentIcons.keys.toList();
              setState(() => _selectedPaymentPage =
                  keepName == null ? 0 : list.indexOf(keepName) + 1);
              setSheet(() {});
            } catch (_) {
              if (sheetContext.mounted) {
                ScaffoldMessenger.of(sheetContext)
                    .showSnackBar(SnackBar(content: Text(T.get('saveError'))));
              }
            }
          }

          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(T.get('myAccounts'),
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.w800)),
                Padding(
                  padding: const EdgeInsets.only(top: 2, bottom: 14),
                  child: Text(T.get('tapCardToView'),
                      maxLines: Readable.largeText(context) ? 4 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12, color: colors.onSurfaceVariant)),
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      card(
                        null,
                        _selectedPaymentPage == 0,
                        () => choose(null, sheetContext),
                      ),
                      ReorderableListView(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        buildDefaultDragHandles: false,
                        proxyDecorator: (child, _, __) =>
                            Material(color: Colors.transparent, child: child),
                        onReorderItem: (oldIndex, newIndex) {
                          final keepName = selectedName();
                          final next = [...names];
                          next.insert(newIndex, next.removeAt(oldIndex));
                          setSheet(() => names = next);
                          persist(next, keepName);
                        },
                        children: [
                          for (final (i, name) in names.indexed)
                            ReorderableDelayedDragStartListener(
                              key: ValueKey(name),
                              index: i,
                              child: card(
                                name,
                                selectedName() == name,
                                () => choose(name, sheetContext),
                                trailing: names.length < 2
                                    ? null
                                    : ReorderableDragStartListener(
                                        index: i,
                                        child: Padding(
                                          padding: const EdgeInsets.all(6),
                                          child: Icon(
                                              Icons.drag_indicator_rounded,
                                              color: Colors.white
                                                  .withValues(alpha: .85)),
                                        ),
                                      ),
                              ),
                            ),
                        ],
                      ),
                      if (_paymentIcons.containsKey(reserved))
                        card(
                          reserved,
                          selectedName() == reserved,
                          () => choose(reserved, sheetContext),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildUserProfileHeader(
      {required double? currentBalance,
      Widget? trailing,
      String? paymentScope}) {
    // The card takes the chosen account's name, icon and colour; all
    // accounts use the app's accent.
    final displayName =
        paymentScope == null ? T.get('allAccounts') : shownName(paymentScope);
    final colors = Theme.of(context).colorScheme;
    final Color from, to;
    if (paymentScope == null) {
      from = Readable.underWhite(colors.primary);
      to = Readable.underWhite(colors.secondary);
    } else {
      from = Readable.underWhite(_paymentColorOf(paymentScope));
      final hsl = HSLColor.fromColor(from);
      to = hsl
          .withLightness((hsl.lightness - .16).clamp(0.0, 1.0))
          .withHue((hsl.hue + 18) % 360)
          .toColor();
    }
    final locale = languageNotifier.value == 'th' ? 'th' : 'en';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(28),
        onTap: _showAccountSwitcher,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: LinearGradient(
              colors: [from, to],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                  color: from.withValues(alpha: .30),
                  blurRadius: 22,
                  offset: const Offset(0, 10)),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: Colors.white.withValues(alpha: .22),
                foregroundColor: Colors.white,
                child: Icon(
                    paymentScope == null
                        ? Icons.account_balance_wallet_rounded
                        : _paymentIconOf(paymentScope),
                    size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    ScrambleText(
                      T.get('currentBalance'),
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: .95),
                          fontSize: 11),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        currentBalance == null
                            ? '--'
                            : NumberFormat.currency(
                                locale: locale,
                                symbol: '฿',
                                decimalDigits: 2,
                              ).format(currentBalance),
                        maxLines: 1,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            height: 1.15),
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                // The account button lives beside the profile.
                trailing,
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Back: first to the top of the page, then once more (within two
    // seconds of the hint) to leave the app.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: _buildPage(context),
    );
  }

  Widget _buildPage(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: languageNotifier,
      builder: (context, currentLang, child) {
        return Listener(
          onPointerDown: (_) {
            _focusedCategoryAtPointerDown = _selectedChartCategory;
            if (_selectedChartCategory != null) {
              setState(() => _selectedChartCategory = null);
            }
          },
          onPointerCancel: (_) => _focusedCategoryAtPointerDown = null,
          child: PatternBackground(
              pattern: BgPattern.circuit,
              child: Scaffold(
                backgroundColor: Colors.transparent,
                extendBodyBehindAppBar: true,
                appBar: PreferredSize(
                  preferredSize: const Size.fromHeight(kToolbarHeight),
                  child: ValueListenableBuilder<bool>(
                    valueListenable: _chromeHidden,
                    builder: (context, hidden, child) => IgnorePointer(
                      ignoring: hidden,
                      child: AnimatedSlide(
                        offset: hidden ? const Offset(0, -1) : Offset.zero,
                        duration: Duration(milliseconds: hidden ? 180 : 140),
                        curve: Curves.easeOutCubic,
                        child: child,
                      ),
                    ),
                    child: AppBar(
                      // Clear over the page background at the top; solid as
                      // soon as the page slides under it, so the title and
                      // the settings button never sit on the cards or chart.
                      backgroundColor: WidgetStateColor.resolveWith((states) =>
                          states.contains(WidgetState.scrolledUnder)
                              ? Theme.of(context).scaffoldBackgroundColor
                              : Colors.transparent),
                      title: ScrambleText(T.get('appTitle')),
                      actions: [
                        // Draws nothing: a home-screen widget that opened
                        // the app shows its account here.
                        WidgetLaunchListener(
                          onOpenAccount: _onWidgetAccount,
                          child: const SizedBox.shrink(),
                        ),
                        NoticeBell(
                          slipsWaiting: () async =>
                              (await _slipInbox.loadDrafts()).length,
                          onOpenSlipInbox: _showSlipInboxSheet,
                          onOpenSlipPage: _openSlipPage,
                        ),
                        IconButton(
                          key: _tourSettingsKey,
                          icon: const Icon(Icons.settings_rounded),
                          tooltip: T.get('settings'),
                          onPressed: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (context) => const SettingsScreen()),
                            );
                            if (mounted) {
                              setState(() => _selectedPaymentPage = 0);
                            }
                            _loadCustomSettings();
                            // Settings may have asked for the tour again.
                            if (mounted) _queueTour();
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                body: ContentWidth(
                    maxWidth: 840,
                    child: SafeArea(
                      top: false,
                      child: Column(
                        children: [
                          Expanded(
                            child: StreamBuilder<QuerySnapshot>(
                              stream: _transactionsStream,
                              initialData: widget.initialSnapshot,
                              builder: (context, snapshot) {
                                // The bar floats over the page, so every body starts
                                // below it and scrolls up underneath it.
                                final topInset =
                                    MediaQuery.paddingOf(context).top;
                                final paymentSelector =
                                    _buildPaymentPageSelector(
                                  _paymentIcons.keys.toList(),
                                );
                                if (snapshot.hasError && !snapshot.hasData) {
                                  return Column(
                                    children: [
                                      SizedBox(height: topInset),
                                      _buildUserProfileHeader(
                                          currentBalance: null,
                                          trailing: paymentSelector),
                                      Expanded(
                                        child: Center(
                                            child: StateMessage(
                                          kind: StateKind.error,
                                          title: T.get('loadError'),
                                          message: T.get('loadErrorHint'),
                                        )),
                                      ),
                                    ],
                                  );
                                }
                                if (!snapshot.hasData) {
                                  return Padding(
                                    padding: EdgeInsets.only(top: topInset),
                                    child: const DashboardSkeletonBody(),
                                  );
                                }

                                final querySnapshot = snapshot.data!;
                                if (!identical(
                                    _cachedSnapshot, querySnapshot)) {
                                  _cachedSnapshot = querySnapshot;
                                  _reconcilePendingDeletes(querySnapshot);
                                  _cachedParsedTransactions = querySnapshot.docs
                                      .where((doc) =>
                                          (doc.data() as Map<String, dynamic>)[
                                              'deletedAt'] ==
                                          null)
                                      .map((doc) {
                                    final data = Map<String, dynamic>.from(
                                        doc.data() as Map<String, dynamic>);
                                    data['id'] = doc.id;
                                    return TransactionModel.fromMap(data);
                                  }).toList();
                                  _cachedPendingDeleteKey = null;
                                }
                                final pendingDeleteKey =
                                    (_pendingDeleteIds.toList()..sort())
                                        .join('\u0000');
                                if (_cachedPendingDeleteKey !=
                                    pendingDeleteKey) {
                                  _cachedPendingDeleteKey = pendingDeleteKey;
                                  _cachedAvailableTransactions =
                                      _cachedParsedTransactions
                                          .where((tx) => !_pendingDeleteIds
                                              .contains(tx.id))
                                          .toList();
                                  _cachedTransactionsById
                                    ..clear()
                                    ..addEntries(_cachedAvailableTransactions
                                        .map((tx) => MapEntry(tx.id, tx)));
                                  _scheduleFillReconcile();
                                }
                                final allTransactions =
                                    _cachedAvailableTransactions;
                                NoahSyncService.publishSoon(
                                  allTransactions,
                                  linked: () => AccountService.user != null,
                                );
                                HomeWidgetService.publishSoon(
                                  allTransactions,
                                  session: _widgetSession,
                                  accounts: _paymentIcons.keys.toList(),
                                  accountColor: (a) =>
                                      _paymentColorOf(a).toARGB32(),
                                  categoryColor: (c) => _colorOf(c).toARGB32(),
                                );

                                final payments = _paymentIcons.keys.toList();
                                final selectedIndex = _selectedPaymentPage
                                    .clamp(0, payments.length)
                                    .toInt();
                                final paymentScope = selectedIndex == 0
                                    ? null
                                    : payments[selectedIndex - 1];
                                final accountTransactions =
                                    allTransactions.where(
                                  (tx) =>
                                      !tx.hiddenFromDashboard &&
                                      (paymentScope == null ||
                                          tx.paymentMethod == paymentScope),
                                );
                                final currentBalance =
                                    accountTransactions.fold<double>(
                                  0,
                                  (total, tx) =>
                                      total +
                                      (tx.isExpense ? -tx.amount : tx.amount),
                                );
                                return Column(
                                  children: [
                                    Expanded(
                                      child: _buildContent(
                                        allTransactions,
                                        paymentScope: paymentScope,
                                        paymentSelector: paymentSelector,
                                        profileBalance: currentBalance,
                                        topInset: topInset,
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    )),
                bottomNavigationBar: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 240),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) => SizeTransition(
                    sizeFactor: animation,
                    alignment: Alignment.topCenter,
                    child: SlideTransition(
                      position:
                          Tween(begin: const Offset(0, .4), end: Offset.zero)
                              .animate(animation),
                      child: FadeTransition(opacity: animation, child: child),
                    ),
                  ),
                  child: _selectedTransactionIds.isEmpty
                      ? const SizedBox.shrink(key: ValueKey('no-selection'))
                      : KeyedSubtree(
                          key: const ValueKey('selection'),
                          child: _buildSelectionBar(),
                        ),
                ),
                floatingActionButton: ValueListenableBuilder<bool>(
                  valueListenable: _chromeHidden,
                  // While entries are picked the action bar takes their
                  // place, so the add buttons step aside.
                  builder: (context, chromeHidden, _) {
                    final hidden =
                        chromeHidden || _selectedTransactionIds.isNotEmpty;
                    return IgnorePointer(
                      ignoring: hidden,
                      child: AnimatedSlide(
                        offset: hidden ? const Offset(0, 1.3) : Offset.zero,
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeInOutCubic,
                        child: AnimatedOpacity(
                          opacity: hidden ? 0 : 1,
                          duration: const Duration(milliseconds: 180),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              if (SlipReaderService.supported) ...[
                                FloatingActionButton(
                                  key: _tourSlipKey,
                                  heroTag: 'addFromSlipFab',
                                  tooltip: T.get('scanSlip'),
                                  onPressed: _openSlipPage,
                                  child: const Icon(
                                      Icons.document_scanner_rounded),
                                ),
                                const SizedBox(height: 12),
                              ],
                              FloatingActionButton(
                                key: _tourAddKey,
                                heroTag: 'addTransactionFab',
                                tooltip: T.get('addTransaction'),
                                onPressed: () =>
                                    _showAddTransactionSheet(context),
                                child: const Icon(Icons.add_rounded),
                              ),
                              if (_undoTransaction != null) ...[
                                const SizedBox(height: 10),
                                _buildUndoNotice(_undoTransaction!),
                              ],
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              )),
        );
      },
    );
  }
}

/// The part of the ring drawn so far: a sector from 3 o'clock, where the
/// first slice starts, running clockwise.
class _SweepClipper extends CustomClipper<Path> {
  const _SweepClipper(this.progress);
  final double progress;

  @override
  Path getClip(Size size) {
    final whole = Offset.zero & size;
    if (progress >= 1) return Path()..addRect(whole.inflate(size.width));
    final center = whole.center;
    return Path()
      ..moveTo(center.dx, center.dy)
      ..arcTo(Rect.fromCircle(center: center, radius: size.width), 0,
          progress * 2 * math.pi, false)
      ..close();
  }

  @override
  bool shouldReclip(_SweepClipper old) => old.progress != progress;
}
