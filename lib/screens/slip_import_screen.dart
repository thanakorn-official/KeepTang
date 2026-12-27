import '../widgets/new_accounts_sheet.dart';
import '../widgets/safe_sheet.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kDebugMode;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../widgets/state_message.dart';
import '../widgets/content_width.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../main.dart' show languageNotifier;
import '../models/payment_account.dart';
import '../models/transaction_model.dart';
import '../services/balance_fill_service.dart';
import '../services/slips/bank_logo_detector.dart';
import '../services/slips/duplicate_detector.dart';
import '../services/guest_service.dart';
import '../services/onboarding_service.dart';
import '../services/payment_account_store.dart';
import '../services/slips/slip_image_store.dart';
import '../services/slips/slip_import_planner.dart';
import '../services/slips/slip_party_extractor.dart';
import '../services/slips/slip_reader_service.dart';
import '../services/smart_memory_service.dart';
import '../utils/l10n.dart';
import '../utils/shown_name.dart';
import '../utils/money.dart';
import '../onboarding/onboarding_config.dart';
import '../onboarding/onboarding_state.dart';
import '../widgets/slip_preview.dart';
import '../widgets/coach_tour.dart';
import '../widgets/page_hint.dart';
import '../widgets/pattern_background.dart';
import '../onboarding/steps/payment_sheet.dart';
import '../onboarding/onboarding_widgets.dart';
import '../widgets/slip_permission_panel.dart';
import '../widgets/kind_tabs.dart';
import '../widgets/scramble_text.dart';

class _Item {
  _Item(this.plan, this.name, this.imagePath, this.rawText)
      : reference = (plan.referenceNumber ?? '').replaceAll('…', '').trim(),
        kind = plan.kind,
        amountSatang = plan.amountSatang,
        at = plan.at,
        title = T.get('slipFixedTitle'),
        from = plan.fromAccount,
        to = plan.toAccount,
        newFrom = plan.newFromAccount,
        newTo = plan.newToAccount,
        selected = plan.status == SlipStatus.ready;
  final SlipImportCandidate plan;
  final String name;
  final String imagePath;
  final String rawText;

  /// Bank transaction/reference number; saved with the transaction.
  String reference;
  SlipKind kind;
  int? amountSatang;
  DateTime at;
  String title;
  String? category;
  PaymentAccount? from;
  PaymentAccount? to;
  NewAccountProposal? newFrom;
  NewAccountProposal? newTo;
  bool selected;
  bool edited = false;

  bool get skipped =>
      plan.status == SlipStatus.duplicate || plan.status == SlipStatus.notSlip;
}

/// Which slips the results list shows.
enum _Filter { all, ready, review, skipped }

/// How the results are put into folders.
enum _GroupBy { bank, month }

/// Which photos to scan for slips.
enum ScanRange { today, week, month, thisMonth, custom, all }

/// Upper bound per scan so "all time" cannot run for hours; the user can
/// scan again for older photos by narrowing the period.

/// Setup data handed to the import screen while onboarding is still running,
/// before any Guest/Account exists. Nothing is read from or written to the
/// workspace in this mode; the confirmed result is returned instead.
class StagedSetup {
  const StagedSetup({
    required this.accounts,
    required this.categories,
    required this.kinds,
    this.priorProbes = const [],
  });
  final List<PaymentAccount> accounts;
  final List<String> categories;
  final Map<String, CategoryKind> kinds;
  final List<DuplicateProbe> priorProbes;
}

/// Result of a staged import, applied to [OnboardingState.stageImport].
class StagedImportResult {
  const StagedImportResult({
    required this.transactions,
    required this.slips,
    required this.newAccounts,
    required this.probes,
  });
  final List<StagedTransaction> transactions;
  final List<StagedSlipPreview> slips;
  final List<PaymentDraft> newAccounts;
  final List<DuplicateProbe> probes;
}

/// Progress of a background read, shown as a small badge by the host.
class SlipScanProgress {
  const SlipScanProgress({
    this.reading = false,
    this.done = 0,
    this.total = 0,
    this.hasResults = false,
  });
  final bool reading;
  final int done;
  final int total;

  /// Slips were read that the user has not confirmed yet.
  final bool hasResults;
  double? get fraction => total == 0 ? null : done / total;
}

/// Gallery import (and optional scan of recent photos): OCR -> preview ->
/// explicit confirmation. Nothing is saved until the user confirms.
class SlipImportScreen extends StatefulWidget {
  const SlipImportScreen({
    super.key,
    this.autoScanEnabled = false,
    this.staged,
    this.progress,
    this.onNext,
    this.onClose,
    this.onResult,
    this.forAccount,
    this.pendingInbox = 0,
    this.onOpenInbox,
    this.showAutoScan = false,
    this.onAutoScanChanged,
    this.stepNumber,
    this.stepCount,
  });

  /// Shown as a setup step: the same progress bar as the other steps.
  final int? stepNumber;
  final int? stepCount;

  /// Hosted in onboarding: the auto-scan switch only reports its value here
  /// (saved when setup finishes) and never starts a scan itself.
  final ValueChanged<bool>? onAutoScanChanged;

  /// The full slip page (from the main page or Settings): the auto-scan
  /// switch sits in the app bar, its box explains it while it is on, and
  /// with it on, opening the page reads the slips among new photos.
  final bool showAutoScan;

  /// Slips waiting in the older slip inbox; a tile opens it with
  /// [onOpenInbox].
  final int pendingInbox;
  final VoidCallback? onOpenInbox;
  final bool autoScanEnabled;

  /// Opened from one account ("upload this account's slips"): every slip is
  /// booked on it, and afterwards its carried balance is worked out again.
  final PaymentAccount? forAccount;

  /// Hosted inside the onboarding flow (not as its own route): the host gets
  /// progress here, "Next" lets the user move on while reading continues,
  /// [onClose] leaves the screen and [onResult] receives the confirmed slips.
  final ValueNotifier<SlipScanProgress>? progress;
  final VoidCallback? onNext;
  final VoidCallback? onClose;
  final void Function(StagedImportResult)? onResult;

  /// Set while onboarding: results are returned, not saved.
  final StagedSetup? staged;

  @override
  State<SlipImportScreen> createState() => _SlipImportScreenState();
}

class _SlipImportScreenState extends State<SlipImportScreen>
    with WidgetsBindingObserver {
  final _items = <_Item>[];

  /// The auto-scan switch and what the system allows (see
  /// [SlipImportScreen.showAutoScan]).
  bool _autoScan = false;
  PermissionState? _photoAccess;
  bool _askingAccess = false;

  /// The card with the auto-scan switch and the photo-access button,
  /// opened from the top-right button.
  bool _autoScanOpen = false;

  bool get _hasAutoScan =>
      widget.showAutoScan || widget.onAutoScanChanged != null;

  /// Accounts the user created by hand from a slip (saved on confirm).
  final List<PaymentAccount> _manualAccounts = [];
  List<PaymentAccount> _accounts = [];
  final List<DuplicateProbe> _existing = [];
  List<String> _categories = [];
  bool _loading = true;
  bool _loadFailed = false;
  bool _reading = false;
  bool _saving = false;
  String? _error;
  int _failed = 0;
  int _done = 0;
  bool _cancelRead = false;
  ScanRange _range = ScanRange.week;

  /// Looking through the phone's photos before reading starts.
  bool _finding = false;
  int _foundPhotos = 0;

  /// How the photos were chosen, for the status steps.
  bool _fromScan = false;
  DateTime? _readStart;
  _Filter _filter = _Filter.all;
  _GroupBy _groupBy = _GroupBy.bank;
  DateTimeRange? _customRange;
  String? _scanNote;
  int _total = 0;

  @override
  void initState() {
    super.initState();
    if (_hasAutoScan) WidgetsBinding.instance.addObserver(this);
    if (widget.onAutoScanChanged != null) {
      _autoScan = widget.autoScanEnabled;
      _autoScanOpen = true;
    }
    _load();
  }

  @override
  void dispose() {
    if (_hasAutoScan) WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Photo access may be changed in the system settings and come back; a
  // slip saved in a bank app meanwhile is picked up on the way back.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _refreshAccess().then((_) {
      if (_photoAccess?.hasAccess == true) _maybeAutoScan();
    });
  }

  /// Reads what the system allows WITHOUT showing its prompt.
  Future<void> _refreshAccess() async {
    if (!_hasAutoScan || !SlipReaderService.supported) return;
    try {
      final ps = await PhotoManager.getPermissionState(
          requestOption: slipPermissionOption);
      if (mounted) setState(() => _photoAccess = ps);
    } catch (_) {}
  }

  /// Shows the system prompt; once access was refused for good the system
  /// no longer shows it, so its settings page opens instead.
  Future<bool> _askForAccess({bool settingsIfRefused = false}) async {
    setState(() => _askingAccess = true);
    try {
      final ps = await PhotoManager.requestPermissionExtend(
          requestOption: slipPermissionOption);
      if (!mounted) return false;
      setState(() => _photoAccess = ps);
      if (!ps.hasAccess && settingsIfRefused) await PhotoManager.openSetting();
      return ps.hasAccess;
    } catch (_) {
      return false;
    } finally {
      if (mounted) setState(() => _askingAccess = false);
    }
  }

  /// The switch: on shows its box, asks for photo access and, when allowed,
  /// looks for new slips straight away; off just stops it.
  Future<void> _setAutoScan(bool on) async {
    setState(() => _autoScan = on);
    final hosted = widget.onAutoScanChanged;
    if (hosted == null) {
      await OnboardingService.setAutoScan(on);
    } else {
      hosted(on);
    }
    if (!on || !mounted) return;
    if (_photoAccess?.hasAccess != true && !await _askForAccess()) {
      // During setup it only stays on once the photos may be read.
      if (hosted != null && mounted) {
        setState(() => _autoScan = false);
        hosted(false);
      }
      return;
    }
    await _maybeAutoScan();
  }

  /// With auto scan on, photos taken since the last look (the past week the
  /// first time) are read; the slips among them wait here to be checked and
  /// nothing is saved until the user presses save.
  Future<void> _maybeAutoScan() async {
    if (!widget.showAutoScan ||
        !_autoScan ||
        !mounted ||
        _items.isNotEmpty ||
        _reading ||
        _finding ||
        _loadFailed ||
        !SlipReaderService.supported) {
      return;
    }
    try {
      final ps = await PhotoManager.getPermissionState(
          requestOption: slipPermissionOption);
      if (!mounted) return;
      setState(() => _photoAccess = ps);
      if (!ps.hasAccess) return;
    } catch (_) {
      return;
    }
    final now = DateTime.now();
    final last = await OnboardingService.lastAutoScan();
    if (!mounted) return;
    final start = last == null || last.isAfter(now)
        ? now.subtract(const Duration(days: 7))
        : last;
    setState(() {
      _finding = true;
      _foundPhotos = 0;
      _fromScan = true;
      _scanNote = null;
    });
    try {
      await _findAndRead(DateTimeRange(start: start, end: now));
      // A stopped read leaves the rest for the next look.
      if (!_cancelRead) await OnboardingService.setLastAutoScan(now);
    } catch (_) {
      // Reading photos failed this time; the next visit tries again.
    } finally {
      if (mounted && _finding) setState(() => _finding = false);
    }
  }

  void _pub() => widget.progress?.value = SlipScanProgress(
        reading: _reading,
        done: _done,
        total: _total,
        hasResults: _items.any((i) => !i.skipped),
      );

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadFailed = false;
      _error = null;
    });
    final staged = widget.staged;
    if (staged != null) {
      _accounts = [...staged.accounts];
      _categories = [...staged.categories, PaymentAccountStore.reservedName];
      _existing
        ..clear()
        ..addAll(staged.priorProbes);
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      _accounts = await PaymentAccountStore.load(prefs);
      final raw = prefs.getString(
          GuestService.workspacePreferenceKey('app_categories_list'));
      _categories = raw == null
          ? [PaymentAccountStore.reservedName]
          : (jsonDecode(raw) as List).map((e) => '$e').toList();
      // Duplicate checking needs the existing transactions; without them we
      // refuse to import rather than risk double-recording money.
      final snap = await GuestService.activeDocument
          .collection('transactions')
          .orderBy('date', descending: true)
          .limit(3000)
          .get()
          .timeout(const Duration(seconds: 15));
      _existing.clear();
      for (final d in snap.docs) {
        final data = d.data();
        if (data['amount'] is! num || data['date'] is! String) continue;
        _existing.add(DuplicateProbe(
          amountSatang: Money.fromBaht(data['amount'] as num),
          at: DateTime.tryParse(data['date'] as String) ?? DateTime(1970),
          referenceNumber:
              (data['referenceNumber'] ?? data['transactionNo'])?.toString(),
          accountName: data['paymentMethod']?.toString(),
          counterparty: data['title']?.toString(),
        ));
      }
    } catch (_) {
      _loadFailed = true;
      _error = 'obSaveFailed';
    }
    if (widget.showAutoScan) {
      _autoScan = await OnboardingService.autoScanEnabled();
    }
    if (_hasAutoScan) await _refreshAccess();
    if (mounted) setState(() => _loading = false);
    if (_autoScan) _maybeAutoScan();
  }

  /// Every slip lands in the same category (the reserved "unspecified" one),
  /// whatever its kind, so imported slips are easy to find and review later.
  /// The user can still change it per item.
  String _defaultCategory(SlipKind kind) => PaymentAccountStore.reservedName;

  Future<void> _processPaths(List<(String, DateTime?)> files) =>
      _process(files.length, (i) async => files[i]);

  final Set<String> _openFolders = {};
  final Map<String, int> _folderShown = {};
  DateTime _lastPaint = DateTime.fromMillisecondsSinceEpoch(0);

  /// Repaints at most about twice a second: with thousands of slips a
  /// rebuild per image made the whole list O(n^2) and froze the UI.
  void _bump() {
    final now = DateTime.now();
    if (!mounted ||
        now.difference(_lastPaint) < const Duration(milliseconds: 600)) {
      return;
    }
    _lastPaint = now;
    setState(() {});
  }

  /// Reads [total] images one by one ([at] resolves the i-th file lazily so
  /// large photo ranges never sit in memory), with progress and cancel.
  Future<void> _process(
    int total,
    Future<(String, DateTime?)?> Function(int i) at,
  ) async {
    setState(() {
      _reading = true;
      _cancelRead = false;
      _failed = 0;
      _done = 0;
      _total = total;
      _error = null;
      _readStart = DateTime.now();
      _filter = _Filter.all;
    });
    _pub();
    for (var i = 0; i < total; i++) {
      if (!mounted) return;
      if (_cancelRead) break;
      final f = await at(i);
      if (f == null) {
        _done++;
        _bump();
        _pub();
        continue;
      }
      final read = await SlipReaderService.read(f.$1);
      _done++;
      _bump();
      _pub();
      if (read == null) {
        _failed++;
        continue;
      }
      // The logo only helps when the text does not name the issuing bank.
      String? logoBank;
      if (SlipPartyExtractor.detectIssuer(read.rawText) == null) {
        try {
          logoBank =
              await BankLogoDetector.detect(await File(f.$1).readAsBytes());
        } catch (_) {}
      }
      final plan = SlipImportPlanner.plan(
        ocr: read.ocr,
        rawText: read.rawText,
        accounts: _accounts,
        existing: _existing,
        fallbackAt: f.$2 ?? DateTime.now(),
        logoBank: logoBank,
        qr: read.qr,
      );
      final name = f.$1.split(RegExp(r'[\\/]')).last;
      if (kDebugMode) {
        // Debug builds only: one line per slip so accuracy can be measured.
        debugPrint('SLIPREAD\t$name\t${plan.status.name}\t${plan.amountSatang}'
            '\t${plan.referenceNumber}\t${plan.at.toIso8601String()}'
            '\t${plan.issuerBank}\t${plan.sender}\t${plan.recipient}'
            '\t${plan.reviewReasons.map((r) => r.name).join(',')}');
      }
      if (plan.status == SlipStatus.notSlip) {
        _items.add(_Item(plan, name, f.$1, read.rawText));
        continue;
      }
      // Later files in this batch are checked against earlier ones too.
      if (plan.amountSatang != null && plan.status != SlipStatus.duplicate) {
        _existing.add(DuplicateProbe(
          amountSatang: plan.amountSatang!,
          at: plan.at,
          hasTime: !plan.reviewReasons.contains(ReviewReason.missingTime),
          referenceNumber: plan.referenceNumber,
          accountName: (plan.fromAccount ?? plan.toAccount)?.name,
          counterparty:
              plan.kind == SlipKind.income ? plan.sender : plan.recipient,
        ));
      }
      final item = _Item(plan, name, f.$1, read.rawText)
        ..category = _defaultCategory(plan.kind);
      _bookOnForAccount(item);
      _items.add(item);
      _bump();
    }
    if (mounted) setState(() => _reading = false);
    _pub();
  }

  /// With [SlipImportScreen.forAccount], the user's side of every slip is
  /// that account.
  void _bookOnForAccount(_Item item) {
    final acc = widget.forAccount;
    if (acc == null) return;
    final live = _accounts.firstWhere((a) => a.id == acc.id, orElse: () => acc);
    switch (item.kind) {
      case SlipKind.expense:
        item
          ..from = live
          ..newFrom = null;
      case SlipKind.income:
        item
          ..to = live
          ..newTo = null;
      case SlipKind.transfer:
        if (item.from?.id != live.id && item.to?.id != live.id) {
          item
            ..from = live
            ..newFrom = null;
        }
    }
  }

  Future<void> _pickGallery() async {
    final picked = await ImagePicker().pickMultiImage(limit: 50);
    if (picked.isEmpty) return;
    _fromScan = false;
    await _processPaths([for (final x in picked) (x.path, null)]);
  }

  Future<void> _takePhoto() async {
    final shot = await ImagePicker().pickImage(source: ImageSource.camera);
    if (shot == null) return;
    _fromScan = false;
    await _processPaths([(shot.path, DateTime.now())]);
  }

  DateTimeRange? _rangeBounds() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return switch (_range) {
      ScanRange.today => DateTimeRange(start: today, end: now),
      ScanRange.week =>
        DateTimeRange(start: today.subtract(const Duration(days: 6)), end: now),
      ScanRange.month => DateTimeRange(
          start: today.subtract(const Duration(days: 29)), end: now),
      ScanRange.thisMonth =>
        DateTimeRange(start: DateTime(now.year, now.month), end: now),
      ScanRange.custom => _customRange == null
          ? null
          : DateTimeRange(
              start: _customRange!.start,
              end: _customRange!.end
                  .add(const Duration(hours: 23, minutes: 59, seconds: 59)),
            ),
      ScanRange.all => null,
    };
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2010),
      lastDate: now,
      initialDateRange: _customRange,
    );
    if (picked != null && mounted) {
      setState(() {
        _customRange = picked;
        _range = ScanRange.custom;
      });
    }
  }

  /// Scans photos taken in the chosen period (or all of them). Photo access
  /// is asked for only here, after the user pressed "Scan"; without it
  /// nothing is read.
  Future<void> _scanPhotos() async {
    if (_range == ScanRange.custom && _customRange == null) {
      await _pickCustomRange();
      if (_customRange == null) return;
    }
    var ps = await PhotoManager.getPermissionState(
        requestOption: slipPermissionOption);
    if (!ps.hasAccess) {
      ps = await PhotoManager.requestPermissionExtend(
          requestOption: slipPermissionOption);
    }
    if (!ps.hasAccess) {
      if (mounted) setState(() => _error = 'obPermDenied');
      return;
    }
    final bounds = _rangeBounds();
    setState(() {
      _finding = true;
      _foundPhotos = 0;
      _fromScan = true;
      _scanNote = null;
    });
    try {
      await _findAndRead(bounds);
    } finally {
      if (mounted && _finding) setState(() => _finding = false);
    }
  }

  Future<void> _findAndRead(DateTimeRange? bounds) async {
    final paths = await PhotoManager.getAssetPathList(
      type: RequestType.image,
      onlyAll: true,
      filterOption: FilterOptionGroup(
        createTimeCond: bounds == null
            ? DateTimeCond.def()
            : DateTimeCond(min: bounds.start, max: bounds.end),
        orders: const [
          OrderOption(type: OrderOptionType.createDate, asc: false)
        ],
      ),
    );
    if (paths.isEmpty) {
      if (mounted) setState(() => _scanNote = T.get('obScanNone'));
      return;
    }
    final count = await paths.first.assetCountAsync;
    // Every photo in the range is looked at, page by page. Slips are
    // portrait screenshots or saved images, so landscape photos are skipped
    // before the (slow) text recognition.
    final tall = <AssetEntity>[];
    const page = 500;
    for (var start = 0; start < count; start += page) {
      final chunk = await paths.first
          .getAssetListRange(start: start, end: math.min(start + page, count));
      for (final a in chunk) {
        if (a.height > a.width) tall.add(a);
      }
      if (mounted) setState(() => _foundPhotos = tall.length);
    }
    if (mounted) setState(() => _finding = false);
    if (tall.isEmpty) {
      if (mounted) setState(() => _scanNote = T.get('obScanNone'));
      return;
    }
    await _process(tall.length, (i) async {
      final f = await tall[i].file;
      return f == null ? null : (f.path, tall[i].createDateTime);
    });
  }

  // ---- editing -------------------------------------------------------

  Future<void> _edit(_Item item) async {
    final amount = TextEditingController(
        text: item.amountSatang == null
            ? ''
            : Money.format(item.amountSatang!).replaceAll(',', ''));
    final title = TextEditingController(text: item.title);
    final reference = TextEditingController(text: item.reference);
    var kind = item.kind;
    var at = item.at;
    var category = item.category ?? _defaultCategory(kind);
    PaymentAccount? from = item.from;
    PaymentAccount? to = item.to;
    var newFrom = from == null ? item.newFrom : null;
    var newTo = to == null ? item.newTo : null;
    // Every account found in this batch of slips, created or not yet: a
    // slip paid into the user's other account can be booked on it.
    final found = _foundProposals();
    for (final p in [newFrom, newTo]) {
      if (p != null) found.putIfAbsent(proposalKey(p), () => p);
    }
    String? err;

    final ok = await showSafeSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setLocal) {
        final tint = kindColor(_txKind(kind));
        void setKind(TxKind k) => setLocal(() {
              kind = _slipKind(k);
              if (kind != SlipKind.transfer) {
                category = _defaultCategory(kind);
              }
            });
        Widget accountPicker(
            String label,
            PaymentAccount? value,
            NewAccountProposal? proposal,
            void Function(PaymentAccount?, NewAccountProposal?) set) {
          final newValue =
              proposal == null ? null : '__new__${proposalKey(proposal)}';
          return DropdownButtonFormField<String>(
            key: ValueKey('$label|${value?.id}|$newValue|${_accounts.length}'),
            isExpanded: true,
            initialValue: value?.id ?? newValue ?? '__none__',
            decoration: obDecoration(label),
            items: [
              const DropdownMenuItem(
                  value: '__none__',
                  child: Text(PaymentAccountStore.reservedName)),
              for (final a in _accounts)
                DropdownMenuItem(value: a.id, child: Text(a.name)),
              for (final e in found.entries)
                DropdownMenuItem(
                    value: '__new__${e.key}',
                    child: Text(
                        '${T.get('obImportNewAccount')}: ${proposalLabel(e.value, found.values)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis)),
              DropdownMenuItem(
                  value: '__create__',
                  child: Row(children: [
                    const Icon(Icons.add_circle_outline_rounded, size: 18),
                    const SizedBox(width: 8),
                    Text(T.get('obCreateAccountHere')),
                  ])),
            ],
            onChanged: (v) async {
              if (v == '__create__') {
                final made = await _createAccountInline(ctx);
                setLocal(() {
                  if (made != null) set(made, null);
                });
                return;
              }
              setLocal(() {
                if (v != null && v.startsWith('__new__')) {
                  set(null, found[v.substring(7)]);
                } else if (v == '__none__' || v == null) {
                  set(null, null);
                } else {
                  set(_accounts.firstWhere((a) => a.id == v), null);
                }
              });
            },
          );
        }

        return KindSwipe(
            kind: _txKind(kind),
            onChanged: setKind,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                  20, 0, 20, 12 + MediaQuery.of(ctx).viewInsets.bottom),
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
                            SlipThumb(
                                path: item.imagePath,
                                bank: item.plan.issuerBank,
                                size: 60),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(T.get('obEdit'),
                                      style: const TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.w800)),
                                  if (item.plan.issuerBank != null)
                                    Text(item.plan.issuerBank!,
                                        style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: accountColor(
                                                PaymentAccountType.bank,
                                                item.plan.issuerBank))),
                                ],
                              ),
                            ),
                          ]),
                          const SizedBox(height: 14),
                          KindTabs(kind: _txKind(kind), onChanged: setKind),
                          const SizedBox(height: 12),
                          // The amount in the kind's colour, as on the main
                          // page's "add" sheet.
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(22),
                              gradient: LinearGradient(
                                colors: [
                                  tint.withValues(alpha: .16),
                                  tint.withValues(alpha: .05)
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              border: Border.all(
                                  color: err != null
                                      ? Theme.of(ctx).colorScheme.error
                                      : tint.withValues(alpha: .35)),
                            ),
                            child: Column(children: [
                              Text(T.get('amountLabel'),
                                  style: TextStyle(
                                      color: tint,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13)),
                              MediaQuery.withClampedTextScaling(
                                maxScaleFactor: 1.15,
                                child: TextField(
                                  key: const ValueKey('slip-edit-amount'),
                                  controller: amount,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                      fontSize: 34,
                                      fontWeight: FontWeight.w800,
                                      color: tint),
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                          decimal: true),
                                  decoration: InputDecoration(
                                    border: InputBorder.none,
                                    isDense: true,
                                    prefixText: '${Money.symbol} ',
                                    prefixStyle: TextStyle(
                                        fontSize: 26,
                                        fontWeight: FontWeight.w800,
                                        color: tint),
                                  ),
                                ),
                              ),
                              if (err != null)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Text(err!,
                                      style: TextStyle(
                                          color:
                                              Theme.of(ctx).colorScheme.error,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600)),
                                ),
                            ]),
                          ),
                          const SizedBox(height: 12),
                          // Date and time are separate: the time can be corrected
                          // without picking a date first.
                          Row(children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                icon: const Icon(Icons.event_rounded),
                                label: Text(DateFormat('d MMM y').format(at)),
                                onPressed: () async {
                                  final d = await showDatePicker(
                                      context: ctx,
                                      initialDate: at,
                                      firstDate: DateTime(2000),
                                      lastDate: DateTime.now()
                                          .add(const Duration(days: 1)));
                                  if (d == null || !ctx.mounted) return;
                                  setLocal(() => at = DateTime(d.year, d.month,
                                      d.day, at.hour, at.minute));
                                },
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                icon: const Icon(Icons.schedule_rounded),
                                label: Text(DateFormat('HH:mm').format(at)),
                                onPressed: () async {
                                  final t = await showTimePicker(
                                      context: ctx,
                                      initialTime: TimeOfDay.fromDateTime(at));
                                  if (t == null || !ctx.mounted) return;
                                  setLocal(() => at = DateTime(at.year,
                                      at.month, at.day, t.hour, t.minute));
                                },
                              ),
                            ),
                          ]),
                          const SizedBox(height: 12),
                          if (kind != SlipKind.income)
                            accountPicker(T.get('obFromAccount'), from, newFrom,
                                (a, n) {
                              from = a;
                              newFrom = n;
                            }),
                          if (kind == SlipKind.transfer)
                            const SizedBox(height: 12),
                          if (kind != SlipKind.expense)
                            accountPicker(T.get('obToAccount'), to, newTo,
                                (a, n) {
                              to = a;
                              newTo = n;
                            }),
                          if (kind != SlipKind.transfer) ...[
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              initialValue: _categories.contains(category)
                                  ? category
                                  : null,
                              decoration: obDecoration(T.get('categoryLabel')),
                              items: [
                                for (final c in _categories)
                                  DropdownMenuItem(
                                      value: c, child: Text(shownName(c))),
                              ],
                              onChanged: (v) =>
                                  setLocal(() => category = v ?? category),
                            ),
                          ],
                          const SizedBox(height: 12),
                          TextField(
                              controller: title,
                              decoration: obDecoration(T.get('titleLabel'))),
                          const SizedBox(height: 12),
                          TextField(
                            controller: reference,
                            textCapitalization: TextCapitalization.characters,
                            decoration:
                                obDecoration(T.get('transactionReference'))
                                    .copyWith(
                                        prefixIcon:
                                            const Icon(Icons.tag_rounded)),
                          ),
                          if (item.rawText.trim().isNotEmpty)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                onPressed: () => showDialog<void>(
                                  context: ctx,
                                  builder: (d) => AlertDialog(
                                    title: Text(T.get('obRawText')),
                                    content: SingleChildScrollView(
                                        child: SelectableText(item.rawText)),
                                    actions: [
                                      TextButton(
                                          onPressed: () => Navigator.pop(d),
                                          child: Text(T.get('obClose'))),
                                    ],
                                  ),
                                ),
                                icon: const Icon(Icons.text_snippet_rounded,
                                    size: 18),
                                label: Text(T.get('obRawText')),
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
                        onPressed: () => Navigator.pop(ctx, false),
                        child: Text(T.get('cancel')),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: () {
                          final satang = Money.parse(amount.text);
                          if (satang == null || satang == 0) {
                            setLocal(() => err = T.get('obBalanceInvalid'));
                            return;
                          }
                          if (kind == SlipKind.transfer &&
                              from != null &&
                              from?.id == to?.id) {
                            setLocal(() => err = T.get('obReasonAccount'));
                            return;
                          }
                          Navigator.pop(ctx, true);
                        },
                        style: FilledButton.styleFrom(backgroundColor: tint),
                        child: ScrambleText(T.get('save')),
                      ),
                    ),
                  ]),
                ],
              ),
            ));
      }),
    );
    if (ok == true && mounted) {
      setState(() {
        item
          ..kind = kind
          ..amountSatang = Money.parse(amount.text)
          ..at = at
          ..title = title.text.trim()
          ..reference = reference.text.trim()
          ..category = category
          ..from = from
          ..to = to
          ..newFrom = from == null ? newFrom : null
          ..newTo = to == null ? newTo : null
          ..edited = true
          ..selected = true;
      });
    }
    amount.dispose();
    title.dispose();
    reference.dispose();
  }

  /// The new accounts the slips on this page point to (see
  /// [collectProposals]).
  Map<String, NewAccountProposal> _foundProposals() => collectProposals([
        for (final i in _items)
          if (i.plan.status != SlipStatus.notSlip) ...[
            i.newFrom,
            i.newTo,
            i.plan.newFromAccount,
            i.plan.newToAccount
          ]
      ]);

  static TxKind _txKind(SlipKind k) => switch (k) {
        SlipKind.expense => TxKind.expense,
        SlipKind.income => TxKind.income,
        SlipKind.transfer => TxKind.transfer,
      };

  static SlipKind _slipKind(TxKind k) => switch (k) {
        TxKind.expense => SlipKind.expense,
        TxKind.income => SlipKind.income,
        TxKind.transfer => SlipKind.transfer,
      };

  // ---- saving --------------------------------------------------------

  /// Creates an account right from the slip editor, with the same sheet the
  /// Payment accounts page uses. It is available to every slip at once and
  /// saved when the import is confirmed.
  Future<PaymentAccount?> _createAccountInline(BuildContext ctx) async {
    final draft = await showPaymentSheet(
      ctx,
      validator: ({
        required String name,
        required String balanceText,
        required PaymentAccountType type,
        String? editingId,
      }) {
        final n = name.trim();
        if (n.isEmpty) return 'obPaymentNameEmpty';
        if (n.runes.length > 30) return 'obPaymentNameLong';
        if (n == PaymentAccountStore.reservedName) {
          return 'obPaymentNameReserved';
        }
        if (_accounts.any((a) => a.name.toLowerCase() == n.toLowerCase())) {
          return 'obPaymentNameDuplicate';
        }
        if (Money.parse(balanceText) == null) return 'obBalanceInvalid';
        return null;
      },
    );
    if (draft == null) return null;
    final account = PaymentAccount(
      id: draft.id,
      ownerScope: GuestService.workspaceScope,
      type: draft.type,
      name: draft.name,
      bankName: draft.bankName,
      referenceBalanceSatang: draft.balanceSatang,
      referenceAt: DateTime.now(),
      createdFromSlip: true,
    );
    if (mounted) {
      setState(() {
        _accounts = [..._accounts, account];
        _manualAccounts.add(account);
      });
    }
    return account;
  }

  /// The bank's name, or with its account suffix when an account of that
  /// name already exists.
  String _suggestName(NewAccountProposal p, List<PaymentAccount> taken) {
    final clash =
        taken.any((a) => a.name.toLowerCase() == p.bankName.toLowerCase());
    return clash && (p.accountSuffix ?? '').isNotEmpty
        ? '${p.bankName} ${p.accountSuffix}'
        : p.bankName;
  }

  /// Confirmed slips teach the smart memory what these payees usually are.
  /// Failing to learn must never fail the import.
  Future<void> _learnFromSlips(List<StagedTransaction> docs) async {
    try {
      final memory = await SmartMemoryStore.load();
      for (final d in docs) {
        final data = d.data;
        if (data['category'] == 'transfer') continue;
        final amount = data['amount'];
        final at = DateTime.tryParse('${data['date']}');
        if (amount is! num || at == null) continue;
        memory.learn(
          title: '${data['title']}',
          amountSatang: (amount * 100).round(),
          isExpense: data['isExpense'] == 1,
          at: at,
          category: data['category']?.toString(),
          payment: data['paymentMethod']?.toString(),
          fromSlip: true,
        );
      }
      await SmartMemoryStore.save(memory);
    } catch (error) {
      debugPrint('Could not learn from slips: $error');
    }
  }

  Future<void> _confirm() async {
    final chosen = _items
        .where((i) => i.selected && !i.skipped && i.amountSatang != null)
        .toList();
    if (chosen.isEmpty || _saving) return;
    setState(() => _saving = true);
    try {
      // 1. Create proposed accounts: all of them on one sheet, where the
      // user reviews each name and enters its balance now.
      final created = <String, PaymentAccount>{};
      var all = [..._accounts];
      final drafts =
          <String, ({NewAccountProposal p, int n, int out, int inn})>{};
      for (final item in chosen) {
        for (final (p, outgoing) in [
          (item.newFrom, true),
          (item.newTo, false)
        ]) {
          if (p == null) continue;
          final key = '${p.bankName}|${p.accountSuffix ?? ''}';
          final d = drafts[key] ?? (p: p, n: 0, out: 0, inn: 0);
          final amount = item.amountSatang ?? 0;
          drafts[key] = (
            p: p,
            n: d.n + 1,
            out: d.out + (outgoing ? amount : 0),
            inn: d.inn + (outgoing ? 0 : amount),
          );
        }
      }
      if (drafts.isNotEmpty) {
        final keys = drafts.keys.toList();
        final made = await showNewAccountsSheet(
          context,
          existing: all,
          drafts: [
            for (final k in keys)
              NewAccountDraft(
                bankName: drafts[k]!.p.bankName,
                type: drafts[k]!.p.type,
                accountSuffix: drafts[k]!.p.accountSuffix,
                suggestedName: _suggestName(drafts[k]!.p, all),
                slipCount: drafts[k]!.n,
                outSatang: drafts[k]!.out,
                inSatang: drafts[k]!.inn,
              ),
          ],
        );
        if (made == null) return; // user backed out: save nothing
        for (var i = 0; i < keys.length; i++) {
          created[keys[i]] = made[i];
        }
        all = [...all, ...made];
      }
      if (created.isNotEmpty || _manualAccounts.isNotEmpty) {
        if (widget.staged == null) {
          all = [
            ...all,
            for (final m in _manualAccounts)
              if (!all.any((a) => a.id == m.id)) m,
          ];
          await PaymentAccountStore.saveAccounts(all);
        }
        _accounts = all;
      }
      final manualUsed = [
        for (final m in _manualAccounts)
          if (chosen.any((i) => i.from?.id == m.id || i.to?.id == m.id)) m,
      ];
      String nameOf(PaymentAccount? existing, NewAccountProposal? p) {
        if (existing != null) return existing.name;
        if (p != null) {
          return created['${p.bankName}|${p.accountSuffix ?? ''}']!.name;
        }
        return PaymentAccountStore.reservedName;
      }

      // 2. Build the transactions. Ids are fixed up-front so a retried save
      // overwrites instead of duplicating.
      final docs = <StagedTransaction>[];
      for (final item in chosen) {
        final amount = Money.toBaht(item.amountSatang!);
        // Keep the original slip so the saved transaction can show it.
        final slipName = await SlipImageStore.saveFile(item.imagePath);
        final ref = {
          ...TransactionModel.referenceFields(item.reference),
          if (item.plan.issuerBank != null) 'slipBank': item.plan.issuerBank,
          if (slipName != null) 'slipImage': slipName,
        };
        if (item.kind == SlipKind.transfer) {
          final fromName = nameOf(item.from, item.newFrom);
          final toName = nameOf(item.to, item.newTo);
          final transferId = PaymentAccountStore.newId('tr');
          docs.add(StagedTransaction(PaymentAccountStore.newId('tx'), {
            'title': item.title.isEmpty ? T.get('slipFixedTitle') : item.title,
            'amount': amount,
            'date': item.at.toIso8601String(),
            'isExpense': 1,
            'category': 'transfer',
            'paymentMethod': fromName,
            'transferId': transferId,
            ...ref,
          }));
          // Only the outgoing leg carries the bank reference, so a re-import
          // matches exactly one existing transaction.
          docs.add(StagedTransaction(PaymentAccountStore.newId('tx'), {
            'title': item.title.isEmpty ? T.get('slipFixedTitle') : item.title,
            'amount': amount,
            'date': item.at.toIso8601String(),
            'isExpense': 0,
            'category': 'transfer',
            'paymentMethod': toName,
            'transferId': transferId,
            ...ref,
          }));
        } else {
          final expense = item.kind == SlipKind.expense;
          docs.add(StagedTransaction(PaymentAccountStore.newId('tx'), {
            'title': item.title.isEmpty ? T.get('slipFixedTitle') : item.title,
            'amount': amount,
            'date': item.at.toIso8601String(),
            'isExpense': expense ? 1 : 0,
            'category': item.category ?? _defaultCategory(item.kind),
            'paymentMethod': expense
                ? nameOf(item.from, item.newFrom)
                : nameOf(item.to, item.newTo),
            ...ref,
          }));
        }
      }

      if (widget.staged != null) {
        // Onboarding: hand the confirmed result back; it is written once the
        // Guest/Account exists.
        if (!mounted) return;
        final result = StagedImportResult(
          transactions: docs,
          slips: [
            for (final i in chosen)
              StagedSlipPreview(
                imagePath: i.imagePath,
                amountSatang: i.amountSatang!,
                bank: i.plan.issuerBank,
              ),
          ],
          newAccounts: [
            for (final a in [...created.values, ...manualUsed])
              PaymentDraft(
                id: a.id,
                type: a.type,
                name: a.name,
                bankName: a.bankName,
                balanceSatang: a.referenceBalanceSatang,
                createdFromSlip: true,
              ),
          ],
          probes: [
            for (final i in chosen)
              DuplicateProbe(
                amountSatang: i.amountSatang!,
                at: i.at,
                referenceNumber: i.reference.isEmpty ? null : i.reference,
                accountName: (i.from ?? i.to)?.name,
                counterparty: i.kind == SlipKind.income
                    ? i.plan.sender
                    : i.plan.recipient,
              ),
          ],
        );
        if (widget.onResult != null) {
          widget.onResult!(result);
        } else {
          Navigator.pop(context, result);
        }
        return;
      }

      final col = GuestService.activeDocument.collection('transactions');
      final batch = FirebaseFirestore.instance.batch();
      for (final d in docs) {
        batch.set(col.doc(d.id), d.data);
      }
      await batch.commit().timeout(const Duration(seconds: 20));
      await _learnFromSlips(docs);
      // Accounts created here (or the one the slips were uploaded for) get
      // their carried balance worked out: typed balance minus what the
      // slips add up to.
      final fills = <PaymentAccount, (int, int, FillPlan?)>{};
      final toBalance = <PaymentAccount>[
        if (widget.forAccount != null)
          _accounts.firstWhere((a) => a.id == widget.forAccount!.id,
              orElse: () => widget.forAccount!),
        ...created.values,
        ...manualUsed,
      ];
      for (final a in toBalance) {
        var inc = 0, exp = 0;
        for (final d in docs) {
          if (d.data['paymentMethod'] != a.name) continue;
          final satang = Money.fromBaht(d.data['amount'] as num);
          if (d.data['isExpense'] == 1) {
            exp += satang;
          } else {
            inc += satang;
          }
        }
        try {
          fills[a] = (inc, exp, await BalanceFillService.sync(a));
        } catch (error) {
          debugPrint('Could not balance ${a.name}: $error');
        }
      }
      if (!mounted) return;
      final dup =
          _items.where((i) => i.plan.status == SlipStatus.duplicate).length;
      final ignored =
          _items.where((i) => i.plan.status == SlipStatus.notSlip).length;
      final left =
          _items.where((i) => !i.skipped && !chosen.contains(i)).length;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: ScrambleText(T.get('obImportSummary')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${T.get('obImportSaved')}: ${chosen.length}'),
              Text('${T.get('obImportSkippedDup')}: $dup'),
              Text('${T.get('obImportIgnored')}: $ignored'),
              Text('${T.get('obImportLeft')}: $left'),
              if (created.isNotEmpty) ...[
                const SizedBox(height: 8),
                for (final a in created.values)
                  Text('${T.get('obImportNewAccount')}: ${a.name}'),
              ],
              for (final e in fills.entries) ...[
                const SizedBox(height: 12),
                Text('${T.get('fillCalcTitle')} · ${e.key.name}',
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(T
                    .get('fillCalcLine')
                    .replaceAll(
                        '{bal}',
                        Money.format(e.key.referenceBalanceSatang,
                            withSymbol: true))
                    .replaceAll(
                        '{inc}', Money.format(e.value.$1, withSymbol: true))
                    .replaceAll(
                        '{exp}', Money.format(e.value.$2, withSymbol: true))),
                if (e.value.$3 != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      T
                          .get('fillCalcResult')
                          .replaceAll(
                              '{title}',
                              T.get(e.value.$3!.isExpense
                                  ? 'balanceFillExpense'
                                  : 'balanceFillIncome'))
                          .replaceAll(
                              '{amt}',
                              Money.format(e.value.$3!.amountSatang,
                                  withSymbol: true)),
                      style: TextStyle(
                          color: Theme.of(ctx).colorScheme.primary,
                          fontWeight: FontWeight.w600),
                    ),
                  ),
              ],
            ],
          ),
          actions: [
            FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: ScrambleText(T.get('obClose')))
          ],
        ),
      );
      if (mounted) Navigator.pop(context, chosen.length);
    } catch (_) {
      if (mounted) setState(() => _error = 'obSaveFailed');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ---- UI ------------------------------------------------------------

  String _accountText(PaymentAccount? a, NewAccountProposal? p) =>
      a?.name ??
      (p != null
          ? '${T.get('obImportNewAccount')} (${p.bankName})'
          : PaymentAccountStore.reservedName);

  Widget _card(_Item item) {
    final scheme = Theme.of(context).colorScheme;
    final p = item.plan;
    final ready = _isReady(item);
    final (label, statusIcon, color) = switch (p.status) {
      SlipStatus.notSlip => (
          T.get('obImportNotSlip'),
          Icons.block_rounded,
          scheme.outline
        ),
      SlipStatus.duplicate => (
          T.get('obImportDuplicate'),
          Icons.content_copy_rounded,
          scheme.outline
        ),
      _ when ready => (
          T.get('obImportReady'),
          Icons.check_circle_rounded,
          kindColor(TxKind.income)
        ),
      _ => (
          T.get('obImportNeedsReview'),
          Icons.error_rounded,
          Colors.orange.shade800
        ),
    };
    final reasons = item.edited ? const <ReviewReason>{} : p.reviewReasons;
    final tint = kindColor(_txKind(item.kind));
    final (kindKey, kindIcon, sign) = switch (item.kind) {
      SlipKind.transfer => ('obTxTransfer', Icons.swap_horiz_rounded, ''),
      SlipKind.income => ('income', Icons.arrow_downward_rounded, '+'),
      SlipKind.expense => ('expense', Icons.arrow_upward_rounded, '−'),
    };
    final picked = item.selected && !item.skipped;
    final bankColor = accountColor(PaymentAccountType.bank, p.issuerBank);
    // Who the money went to (or came from): the other party, not the user.
    final other =
        (item.kind == SlipKind.income ? p.sender : p.recipient)?.trim() ?? '';
    final muted = scheme.onSurfaceVariant;

    Widget account(IconData icon, String text) => Flexible(
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 16, color: muted),
            const SizedBox(width: 4),
            Flexible(
              child: Text(text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600)),
            ),
          ]),
        );

    return Opacity(
      opacity: item.skipped ? .6 : 1,
      child: Card(
        margin: const EdgeInsets.only(bottom: 12),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: picked
                ? scheme.primary
                : scheme.outlineVariant.withValues(alpha: .5),
            width: picked ? 1.6 : 1,
          ),
        ),
        child: InkWell(
          onTap: item.skipped ? null : () => _edit(item),
          child: IntrinsicHeight(
            child:
                Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // The status at a glance: green ready, orange check, grey
              // left out.
              Container(width: 6, color: color),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 4, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Status on the left, the tick on the right.
                      Row(children: [
                        Icon(statusIcon, size: 18, color: color),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: color)),
                        ),
                        if (!item.skipped)
                          Transform.scale(
                              scale: 1.25,
                              child: Checkbox(
                                value: item.selected,
                                onChanged: item.amountSatang == null
                                    ? null
                                    : (v) => setState(
                                        () => item.selected = v ?? false),
                              )),
                      ]),
                      const SizedBox(height: 4),
                      Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SlipThumb(
                                path: item.imagePath,
                                bank: p.issuerBank,
                                size: 64),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // The amount in its kind's colour.
                                  Text(
                                    item.amountSatang == null
                                        ? '-'
                                        : '$sign${Money.format(item.amountSatang!, withSymbol: true)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 24,
                                        fontWeight: FontWeight.w800,
                                        color: tint),
                                  ),
                                  const SizedBox(height: 4),
                                  Wrap(
                                      spacing: 8,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: tint.withValues(alpha: .13),
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                          child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(kindIcon,
                                                    size: 14, color: tint),
                                                const SizedBox(width: 3),
                                                Text(T.get(kindKey),
                                                    style: TextStyle(
                                                        fontSize: 13,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        color: tint)),
                                              ]),
                                        ),
                                        Text(
                                          DateFormat('d MMM y · HH:mm')
                                              .format(item.at),
                                          style: TextStyle(
                                              fontSize: 14, color: muted),
                                        ),
                                      ]),
                                  if (p.issuerBank != null) ...[
                                    const SizedBox(height: 4),
                                    Text(p.issuerBank!,
                                        style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: bankColor)),
                                  ],
                                ],
                              ),
                            ),
                          ]),
                      if (!item.skipped) ...[
                        const SizedBox(height: 10),
                        // Which of the user's accounts it moves money on.
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          margin: const EdgeInsets.only(right: 8),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHighest
                                .withValues(alpha: .5),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(children: [
                                  if (item.kind != SlipKind.income)
                                    account(
                                        Icons.account_balance_wallet_rounded,
                                        _accountText(item.from, item.newFrom)),
                                  if (item.kind == SlipKind.transfer)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6),
                                      child: Icon(Icons.arrow_forward_rounded,
                                          size: 16, color: tint),
                                    ),
                                  if (item.kind != SlipKind.expense)
                                    account(
                                        Icons.account_balance_wallet_rounded,
                                        _accountText(item.to, item.newTo)),
                                ]),
                                if (other.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Row(children: [
                                    Icon(
                                        item.kind == SlipKind.income
                                            ? Icons.call_received_rounded
                                            : Icons.call_made_rounded,
                                        size: 16,
                                        color: muted),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                          '${T.get(item.kind == SlipKind.income ? 'slipPayer' : 'slipPayee')} $other',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                              fontSize: 14, color: muted)),
                                    ),
                                  ]),
                                ],
                                if (item.reference.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Row(children: [
                                    Icon(Icons.tag_rounded,
                                        size: 16, color: muted),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(item.reference,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                              fontSize: 13, color: muted)),
                                    ),
                                  ]),
                                ],
                              ]),
                        ),
                      ],
                      // What to check, in plain words, with the way to fix it.
                      if (reasons.isNotEmpty && !item.skipped) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                          decoration: BoxDecoration(
                            color: Colors.orange.withValues(alpha: .12),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: Colors.orange.withValues(alpha: .4)),
                          ),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (final r in reasons)
                                  Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 2),
                                    child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Icon(Icons.warning_amber_rounded,
                                              size: 17,
                                              color: Colors.orange.shade800),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                                T.get(switch (r) {
                                                  ReviewReason.missingAmount =>
                                                    'obReasonMissingAmount',
                                                  ReviewReason.missingTime =>
                                                    'obReasonMissingTime',
                                                  ReviewReason.noReference =>
                                                    'obReasonNoReference',
                                                  ReviewReason
                                                        .directionUnknown =>
                                                    'obReasonDirection',
                                                  ReviewReason.accountUnknown =>
                                                    'obReasonAccount',
                                                  ReviewReason
                                                        .possibleDuplicate =>
                                                    'obReasonPossibleDuplicate',
                                                }),
                                                style: TextStyle(
                                                    fontSize: 14,
                                                    fontWeight: FontWeight.w600,
                                                    color: Colors
                                                        .orange.shade900)),
                                          ),
                                        ]),
                                  ),
                                const SizedBox(height: 4),
                                Row(children: [
                                  Icon(Icons.edit_rounded,
                                      size: 15, color: scheme.primary),
                                  const SizedBox(width: 6),
                                  Text(T.get('slipTapFix'),
                                      style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: scheme.primary)),
                                ]),
                              ]),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  // ---- results -------------------------------------------------------

  bool _isReady(_Item i) =>
      !i.skipped &&
      i.amountSatang != null &&
      (i.plan.status == SlipStatus.ready || i.edited);

  bool _inFilter(_Item i) => switch (_filter) {
        _Filter.all => true,
        _Filter.ready => _isReady(i),
        _Filter.review => !i.skipped && !_isReady(i),
        _Filter.skipped => i.skipped,
      };

  /// The three steps on top: pick, check, save.
  Widget _stepper(int current) {
    final scheme = Theme.of(context).colorScheme;
    final labels = [T.get('slipStep1'), T.get('slipStep2'), T.get('slipStep3')];
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(children: [
        for (var i = 0; i < 3; i++) ...[
          Expanded(
            child: Column(children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i + 1 <= current
                      ? scheme.primary
                      : scheme.surfaceContainerHighest,
                  border: i + 1 == current
                      ? Border.all(
                          color: scheme.primary.withValues(alpha: .3), width: 5)
                      : null,
                ),
                child: Center(
                  child: i + 1 < current
                      ? Icon(Icons.check_rounded, color: scheme.onPrimary)
                      : Text('${i + 1}',
                          style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: i + 1 == current
                                  ? scheme.onPrimary
                                  : scheme.onSurfaceVariant)),
                ),
              ),
              const SizedBox(height: 6),
              Text(labels[i],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight:
                          i + 1 == current ? FontWeight.w800 : FontWeight.w500,
                      color: i + 1 <= current
                          ? scheme.onSurface
                          : scheme.onSurfaceVariant)),
            ]),
          ),
          if (i < 2)
            Expanded(
              child: Container(
                height: 3,
                margin: const EdgeInsets.only(bottom: 26),
                decoration: BoxDecoration(
                  color: i + 1 < current
                      ? scheme.primary
                      : scheme.outlineVariant.withValues(alpha: .6),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
        ],
      ]),
    );
  }

  /// A big, plainly labelled button for picking slips.
  /// One big labelled button. The label says it all; the page's one hint
  /// line sits under its heading.
  Widget _bigAction(
      IconData icon, String title, Color tint, VoidCallback? onTap,
      {Key? key}) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      key: key,
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 80),
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border:
                  Border.all(color: tint.withValues(alpha: .35), width: 1.5),
            ),
            child: Row(children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(icon, color: tint, size: 30),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(title,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w800)),
              ),
              Icon(Icons.chevron_right_rounded,
                  size: 30, color: scheme.onSurfaceVariant),
            ]),
          ),
        ),
      ),
    );
  }

  /// Compact pick buttons once slips are on screen.
  Widget _addMoreRow(bool busy) {
    Widget b(IconData icon, String label, VoidCallback onTap) => Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: FilledButton.tonal(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(64),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18)),
              ),
              onPressed: busy ? null : onTap,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 24),
                const SizedBox(height: 4),
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13)),
              ]),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(children: [
        b(Icons.photo_library_rounded, T.get('slipShortPick'), _pickGallery),
        b(Icons.photo_camera_rounded, T.get('slipShortCamera'), _takePhoto),
        b(Icons.manage_search_rounded, T.get('slipShortScan'), _askScanRange),
      ]),
    );
  }

  /// Four big counters that also filter the list.
  Widget _overview() {
    final scheme = Theme.of(context).colorScheme;
    final ready = _items.where(_isReady).length;
    final review = _items.where((i) => !i.skipped && !_isReady(i)).length;
    final skipped = _items.where((i) => i.skipped).length;
    Widget tile(_Filter f, int n, String label, IconData icon, Color tint) {
      final on = _filter == f;
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Material(
            color: on ? tint : tint.withValues(alpha: .1),
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => setState(() => _filter = f),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                child: Column(children: [
                  Icon(icon, size: 20, color: on ? Colors.white : tint),
                  Text('$n',
                      style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: on ? Colors.white : tint)),
                  Text(label,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 11.5,
                          height: 1.15,
                          fontWeight: FontWeight.w600,
                          color: on ? Colors.white : scheme.onSurface)),
                ]),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          tile(_Filter.ready, ready, T.get('slipCountReady'),
              Icons.check_circle_rounded, const Color(0xFF1FA463)),
          tile(_Filter.review, review, T.get('slipCountReview'),
              Icons.error_rounded, Colors.orange.shade800),
          tile(_Filter.skipped, skipped, T.get('slipCountSkipped'),
              Icons.block_rounded, scheme.outline),
          tile(_Filter.all, _items.length, T.get('slipCountAll'),
              Icons.receipt_long_rounded, scheme.primary),
        ]),
      ),
    );
  }

  /// Read slips in folders: one per bank/app (or per month), biggest first;
  /// skipped items share the last folder. Each folder can select all its
  /// slips at once, so a thousand slips are handled a folder at a time.
  List<Widget> _folders() {
    const skippedKey = ' skipped';
    const otherKey = ' other';
    final groups = <String, List<_Item>>{};
    for (final item in _items.where(_inFilter)) {
      final key = item.skipped
          ? skippedKey
          : _groupBy == _GroupBy.month
              ? DateFormat('yyyy-MM').format(item.at)
              : (item.plan.issuerBank ?? otherKey);
      groups.putIfAbsent(key, () => []).add(item);
    }
    if (groups.isEmpty) {
      return [
        StateMessage(
          kind: StateKind.empty,
          compact: true,
          icon: Icons.filter_alt_off_rounded,
          title: T.get('slipNoneInFilter'),
        )
      ];
    }
    final keys = groups.keys.toList()
      ..sort((a, b) {
        if (a == skippedKey) return 1;
        if (b == skippedKey) return -1;
        if (_groupBy == _GroupBy.month) return b.compareTo(a);
        return groups[b]!.length.compareTo(groups[a]!.length);
      });
    final scheme = Theme.of(context).colorScheme;
    final locale = languageNotifier.value == 'en' ? 'en' : 'th';
    String title(String key) {
      if (key == skippedKey) return T.get('obFolderSkipped');
      if (key == otherKey) return T.get('obFolderOther');
      if (_groupBy == _GroupBy.month) {
        final d = DateTime.tryParse('$key-01');
        return d == null ? key : DateFormat('MMMM y', locale).format(d);
      }
      return key;
    }

    return [
      for (final key in keys)
        Builder(builder: (context) {
          final items = groups[key]!;
          final pickable = [
            for (final i in items)
              if (!i.skipped && i.amountSatang != null) i
          ];
          final picked = pickable.where((i) => i.selected).length;
          final small = key != skippedKey && items.length <= 10;
          final tint = key == skippedKey || key == otherKey
              ? scheme.onSurfaceVariant
              : _groupBy == _GroupBy.month
                  ? scheme.primary
                  : accountColor(PaymentAccountType.bank, key);
          return Card(
            clipBehavior: Clip.antiAlias,
            margin: const EdgeInsets.only(bottom: 12),
            child: Theme(
              data:
                  Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                key: PageStorageKey('folder-${_groupBy.name}-$key'),
                initiallyExpanded: small,
                tilePadding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
                leading: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: .15),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    key == skippedKey
                        ? Icons.block_rounded
                        : _groupBy == _GroupBy.month
                            ? Icons.calendar_month_rounded
                            : key == otherKey
                                ? Icons.folder_rounded
                                : Icons.account_balance_rounded,
                    color: tint,
                  ),
                ),
                title: Text(title(key),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800)),
                subtitle: Text(
                  '${items.length} ${T.get('obFolderCount')}'
                  '${key == skippedKey ? '' : ' · ${Money.format(items.fold<int>(0, (total, i) => total + (i.amountSatang ?? 0)), withSymbol: true)}'}',
                  style: const TextStyle(fontSize: 13),
                ),
                trailing: pickable.isEmpty
                    ? null
                    : Tooltip(
                        message: T.get('slipSelectFolder'),
                        child: Transform.scale(
                          scale: 1.25,
                          child: Checkbox(
                            tristate: true,
                            value: picked == 0
                                ? false
                                : picked == pickable.length
                                    ? true
                                    : null,
                            onChanged: (_) => setState(() {
                              final all = picked != pickable.length;
                              for (final i in pickable) {
                                i.selected = all;
                              }
                            }),
                          ),
                        ),
                      ),
                childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                onExpansionChanged: (v) => setState(
                    () => v ? _openFolders.add(key) : _openFolders.remove(key)),
                // Closed folders build nothing; open ones page in 25 at a
                // time so a thousand slips never mount at once.
                children: !_openFolders.contains(key) && !small
                    ? const []
                    : [
                        for (final item in items.take(_folderShown[key] ?? 25))
                          _card(item),
                        if (items.length > (_folderShown[key] ?? 25))
                          TextButton.icon(
                            onPressed: () => setState(() => _folderShown[key] =
                                (_folderShown[key] ?? 25) + 25),
                            icon: const Icon(Icons.expand_more_rounded),
                            label: Text(
                                '${items.length - (_folderShown[key] ?? 25)}'),
                          ),
                      ],
              ),
            ),
          );
        }),
    ];
  }

  // ---- reading status ------------------------------------------------

  String? _eta() {
    final start = _readStart;
    if (start == null || _done < 3 || _done >= _total) return null;
    final per = DateTime.now().difference(start).inMilliseconds / _done;
    final left = Duration(milliseconds: (per * (_total - _done)).round());
    final text = left.inMinutes >= 1
        ? T.get('slipMinutes').replaceAll('{n}', '${left.inMinutes + 1}')
        : T.get('slipSeconds').replaceAll('{n}', '${left.inSeconds + 1}');
    return T.get('slipEta').replaceAll('{t}', text);
  }

  /// What the reader is doing right now, step by step, with live counts.
  Widget _readingPanel() {
    final scheme = Theme.of(context).colorScheme;
    final fraction = _finding || _total == 0 ? null : _done / _total;
    final ready = _items.where(_isReady).length;
    final review = _items.where((i) => !i.skipped && !_isReady(i)).length;
    final skipped = _items.where((i) => i.skipped).length;
    final banks = <String, int>{};
    for (final i in _items) {
      if (i.skipped) continue;
      final b = i.plan.issuerBank ?? T.get('obFolderOther');
      banks[b] = (banks[b] ?? 0) + 1;
    }
    final topBanks = banks.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final eta = _eta();
    final readDone = !_finding && _done >= _total;

    // state: 0 waiting, 1 working, 2 done
    Widget step(int state, IconData icon, String title, String? detail) {
      final color = state == 2
          ? const Color(0xFF1FA463)
          : state == 1
              ? scheme.primary
              : scheme.outline;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(children: [
          SizedBox(
            width: 34,
            height: 34,
            child: state == 1
                ? Padding(
                    padding: const EdgeInsets.all(5),
                    child:
                        CircularProgressIndicator(strokeWidth: 3, color: color),
                  )
                : Icon(
                    state == 2
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: color,
                    size: 28),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(icon, size: 18, color: color),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(title,
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight:
                                state == 1 ? FontWeight.w800 : FontWeight.w600,
                            color: state == 0
                                ? scheme.onSurfaceVariant
                                : scheme.onSurface)),
                  ),
                ]),
                if (detail != null)
                  Text(detail,
                      style: TextStyle(
                          fontSize: 14, color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
        ]),
      );
    }

    Widget counter(String label, int n, Color tint) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: tint.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text('$label  $n',
              style: TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w800, color: tint)),
        );

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        _stepper(1),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _finding
                      ? T.get('slipPhaseFind')
                      : '${T.get('obReadingSlips')}  $_done / $_total',
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child:
                      LinearProgressIndicator(value: fraction, minHeight: 14),
                ),
                const SizedBox(height: 6),
                Row(children: [
                  Text(fraction == null ? '' : '${(fraction * 100).round()}%',
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w800)),
                  const Spacer(),
                  if (eta != null)
                    Text(eta,
                        style: TextStyle(
                            fontSize: 14, color: scheme.onSurfaceVariant)),
                ]),
                const Divider(height: 24),
                step(
                    _finding ? 1 : 2,
                    _fromScan
                        ? Icons.photo_library_rounded
                        : Icons.touch_app_rounded,
                    _fromScan ? T.get('slipPhaseFind') : T.get('slipStep1'),
                    _finding
                        ? T
                            .get('slipPhaseFindNow')
                            .replaceAll('{n}', '$_foundPhotos')
                        : T.count(
                            _fromScan ? 'slipPhaseFindDone' : 'slipPhasePicked',
                            _total)),
                step(
                    _finding ? 0 : (readDone ? 2 : 1),
                    Icons.text_snippet_rounded,
                    T.get('slipPhaseRead'),
                    _finding ? null : '$_done / $_total'),
                step(
                    _finding ? 0 : (readDone ? 2 : 1),
                    Icons.account_tree_rounded,
                    T.get('slipPhaseCheck'),
                    topBanks.isEmpty
                        ? null
                        : topBanks
                            .take(5)
                            .map((e) => '${e.key} ${e.value}')
                            .join(' · ')),
                step(0, Icons.fact_check_rounded, T.get('slipPhaseWait'), null),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          counter(T.get('slipCountReady'), ready, const Color(0xFF1FA463)),
          counter(T.get('slipCountReview'), review, Colors.orange.shade800),
          if (skipped > 0)
            counter(T.get('slipCountSkipped'), skipped, scheme.outline),
          if (_failed > 0)
            counter(T.get('slipCountFailed'), _failed, scheme.error),
        ]),
        const SizedBox(height: 20),
        if (widget.onNext != null && !_finding) ...[
          FilledButton.icon(
            style:
                FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
            onPressed: widget.onNext,
            icon: const Icon(Icons.arrow_forward_rounded),
            label: Text(T.get('slipKeepReading')),
          ),
          const SizedBox(height: 10),
        ],
        OutlinedButton.icon(
          style:
              OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54)),
          onPressed: _cancelRead || _finding
              ? null
              : () => setState(() => _cancelRead = true),
          icon: const Icon(Icons.stop_circle_rounded),
          label: Text(T.get('slipStopKeep')),
        ),
      ],
    );
  }

  String _rangeLabel(ScanRange r) => switch (r) {
        ScanRange.today => T.get('obRangeToday'),
        ScanRange.week => T.get('obRange7'),
        ScanRange.month => T.get('obRange30'),
        ScanRange.thisMonth => T.get('obRangeMonth'),
        ScanRange.custom => _customRange == null
            ? T.get('obRangeCustom')
            : '${DateFormat('d MMM').format(_customRange!.start)} – ${DateFormat('d MMM').format(_customRange!.end)}',
        ScanRange.all => T.get('obRangeAll'),
      };

  /// "Find slips on the phone": a card pops up asking how far back to
  /// look, and the search starts from its button.
  Future<void> _askScanRange() async {
    final start = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setLocal) {
        final scheme = Theme.of(ctx).colorScheme;
        return AlertDialog(
          icon: Icon(Icons.manage_search_rounded,
              size: 32, color: scheme.primary),
          title: Text(T.get('obScanTitle')),
          scrollable: true,
          contentPadding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final r in ScanRange.values)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    key: ValueKey('scan-range-${r.name}'),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                            color: _range == r
                                ? scheme.primary
                                : scheme.outlineVariant)),
                    tileColor: _range == r
                        ? scheme.primaryContainer.withValues(alpha: .5)
                        : null,
                    leading: Icon(
                        _range == r
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_off_rounded,
                        color: _range == r ? scheme.primary : scheme.outline),
                    title: Text(_rangeLabel(r),
                        style: TextStyle(
                            fontWeight: _range == r
                                ? FontWeight.w800
                                : FontWeight.w500)),
                    trailing: r == ScanRange.custom
                        ? const Icon(Icons.date_range_rounded)
                        : null,
                    onTap: () async {
                      if (r == ScanRange.custom) {
                        await _pickCustomRange();
                      } else {
                        setState(() => _range = r);
                      }
                      setLocal(() {});
                    },
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(T.get('cancel'))),
            FilledButton.icon(
              key: const ValueKey('scan-range-start'),
              onPressed: () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.search_rounded),
              label: Text(T.get('obScanStart')),
            ),
          ],
        );
      }),
    );
    if (start == true && mounted) await _scanPhotos();
  }

  Widget _notice(IconData icon, String text, Color tint, {Widget? action}) =>
      Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        decoration: BoxDecoration(
          color: tint.withValues(alpha: .1),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(children: [
          Icon(icon, color: tint),
          const SizedBox(width: 10),
          Expanded(
              child: Text(text,
                  style: TextStyle(
                      fontSize: 14, color: tint, fontWeight: FontWeight.w600))),
          if (action != null) action,
        ]),
      );

  Widget _saveBar(ColorScheme scheme, int selectable) => Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        decoration: BoxDecoration(
          color: scheme.surface,
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: .08),
                blurRadius: 16,
                offset: const Offset(0, -4)),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: double.infinity,
              height: 58,
              child: FilledButton.icon(
                onPressed: selectable == 0 || _saving ? null : _confirm,
                icon: _saving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5))
                    : const Icon(Icons.save_rounded),
                label: Text(
                  selectable == 0
                      ? T.get('slipNothingSelected')
                      : T.count('slipSaveN', selectable),
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
            ),
            if (widget.onNext != null)
              TextButton.icon(
                onPressed: _saving ? null : widget.onNext,
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                label: Text(T.get('obNext')),
              ),
          ],
        ),
      );

  // What the slip page's first-run tour points at.
  final _tourStepsKey = GlobalKey();
  final _tourPickKey = GlobalKey();
  final _tourAutoKey = GlobalKey();
  bool _tourQueued = false;

  /// The full slip page shows its short tour once, when it first opens on
  /// its start screen.
  void _queueTour() {
    if (_tourQueued || !widget.showAutoScan) return;
    _tourQueued = true;
    Future.delayed(const Duration(milliseconds: 700), () {
      if (!mounted || _items.isNotEmpty || _reading || _finding) return;
      CoachTour.maybeShow(context, id: 'slips', steps: [
        CoachStep(
            target: _tourStepsKey,
            icon: Icons.format_list_numbered_rounded,
            title: T.get('tourSlipStepsTitle'),
            text: T.get('tourSlipSteps')),
        CoachStep(
            target: _tourPickKey,
            icon: Icons.photo_library_rounded,
            title: T.get('tourSlipPickTitle'),
            text: T.get('tourSlipPick')),
        CoachStep(
            target: _tourAutoKey,
            icon: Icons.document_scanner_rounded,
            title: T.get('tourSlipAutoTitle'),
            text: T.get('tourSlipAuto')),
      ]);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final selectable = _items
        .where((i) => i.selected && !i.skipped && i.amountSatang != null)
        .length;
    final busy = _reading || _saving || _loadFailed || _finding;
    final hasItems = _items.isNotEmpty;
    final forAccount = widget.forAccount;
    if (!_loading && !hasItems && !busy) _queueTour();

    final start = <Widget>[
      KeyedSubtree(key: _tourStepsKey, child: _stepper(1)),
      SectionTitle(T.get('slipSectionAdd'),
          padding: const EdgeInsets.fromLTRB(2, 4, 2, 10)),
      _bigAction(Icons.photo_library_rounded, T.get('slipPickTitle'),
          scheme.primary, busy ? null : _pickGallery,
          key: _tourPickKey),
      _bigAction(Icons.photo_camera_rounded, T.get('slipCameraTitle'),
          Colors.teal, busy ? null : _takePhoto),
      _bigAction(Icons.manage_search_rounded, T.get('slipScanTitle'),
          Colors.deepPurple, busy ? null : _askScanRange),
      if (_scanNote != null)
        _notice(
            Icons.info_outline_rounded, _scanNote!, scheme.onSurfaceVariant),
    ];

    final results = <Widget>[
      _stepper(selectable > 0 ? 3 : 2),
      _addMoreRow(busy),
      if (_scanNote != null)
        _notice(Icons.info_outline_rounded, _scanNote!,
            Theme.of(context).colorScheme.onSurfaceVariant),
      SectionTitle(T.get('slipSectionOverview'),
          padding: const EdgeInsets.fromLTRB(2, 12, 2, 10)),
      _overview(),
      SectionTitle(T.get('slipSectionList')),
      SegmentedButton<_GroupBy>(
        showSelectedIcon: false,
        segments: [
          ButtonSegment(
              value: _GroupBy.bank,
              icon: const Icon(Icons.account_balance_rounded),
              label: Text(T.get('slipGroupBank'))),
          ButtonSegment(
              value: _GroupBy.month,
              icon: const Icon(Icons.calendar_month_rounded),
              label: Text(T.get('slipGroupMonth'))),
        ],
        selected: {_groupBy},
        onSelectionChanged: (v) => setState(() => _groupBy = v.first),
      ),
      const SizedBox(height: 12),
      ..._folders(),
    ];

    return PatternBackground(
        pattern: BgPattern.grid,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            title: ScrambleText(T.get(widget.showAutoScan
                ? 'slipPageTitle'
                : widget.staged != null
                    ? 'obSlipTitle'
                    : 'obImportTitle')),
            leading: widget.onClose == null
                ? null
                : IconButton(
                    tooltip:
                        MaterialLocalizations.of(context).backButtonTooltip,
                    icon: const Icon(Icons.arrow_back_rounded),
                    onPressed: widget.onClose,
                  ),
            bottom: widget.stepNumber == null || widget.stepCount == null
                ? null
                : PreferredSize(
                    preferredSize: const Size.fromHeight(22),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                      child: StepProgress(
                          stepNumber: widget.stepNumber!,
                          stepCount: widget.stepCount!),
                    ),
                  ),
            actions: [
              if (_hasAutoScan && SlipReaderService.supported)
                Padding(
                  key: _tourAutoKey,
                  padding: const EdgeInsets.only(right: 12),
                  child: Center(
                    child: AutoScanButton(
                      on: _autoScan,
                      open: _autoScanOpen,
                      onTap: _loading
                          ? null
                          : () =>
                              setState(() => _autoScanOpen = !_autoScanOpen),
                    ),
                  ),
                ),
            ],
          ),
          body: ContentWidth(
              child: SafeArea(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _reading || _finding
                    ? _readingPanel()
                    : Column(
                        children: [
                          Expanded(
                            child: ListView(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                              children: [
                                // The page's one hint, right under its title.
                                // The numbered steps already say it on
                                // the start screen; during setup the page
                                // keeps to pictures and labels.
                                if (hasItems || widget.staged == null)
                                  PageHint(T.get(hasItems
                                      ? 'slipTapToEdit'
                                      : 'slipHintStart')),
                                AnimatedSize(
                                  duration: const Duration(milliseconds: 260),
                                  curve: Curves.easeOutCubic,
                                  alignment: Alignment.topCenter,
                                  child: _hasAutoScan &&
                                          _autoScanOpen &&
                                          SlipReaderService.supported
                                      ? AutoScanCard(
                                          on: _autoScan,
                                          onChanged: _askingAccess
                                              ? null
                                              : _setAutoScan,
                                          access: _photoAccess,
                                          busy: _askingAccess,
                                          onAsk: () async {
                                            if (await _askForAccess(
                                                settingsIfRefused: true)) {
                                              _maybeAutoScan();
                                            }
                                          },
                                        )
                                      : const SizedBox(width: double.infinity),
                                ),
                                if (forAccount != null)
                                  _notice(
                                      Icons.account_balance_wallet_rounded,
                                      T.get('slipForAccount').replaceAll(
                                          '{name}', forAccount.name),
                                      scheme.primary),
                                if (widget.pendingInbox > 0 &&
                                    widget.onOpenInbox != null)
                                  _notice(
                                    Icons.inbox_rounded,
                                    T.count('slipInboxPending',
                                        widget.pendingInbox),
                                    Colors.orange.shade800,
                                    action: IconButton(
                                      onPressed: widget.onOpenInbox,
                                      icon: const Icon(
                                          Icons.chevron_right_rounded),
                                    ),
                                  ),
                                if (_error != null)
                                  _notice(Icons.error_outline_rounded,
                                      T.get(_error!), scheme.error,
                                      action: _loadFailed
                                          ? TextButton(
                                              onPressed: _load,
                                              child: Text(T.get('obRetry')))
                                          : null),
                                if (!SlipReaderService.supported)
                                  _notice(
                                      Icons.info_outline_rounded,
                                      T.get('slipOcrUnsupported'),
                                      scheme.error),
                                if (_failed > 0)
                                  _notice(
                                      Icons.broken_image_rounded,
                                      '${T.get('slipOcrFailed')}: $_failed',
                                      Colors.orange.shade800),
                                ...hasItems ? results : start,
                              ],
                            ),
                          ),
                          if (hasItems)
                            _saveBar(scheme, selectable)
                          else if (widget.onNext != null)
                            // The same bottom panel and big button as the
                            // other setup steps.
                            Container(
                              width: double.infinity,
                              padding:
                                  const EdgeInsets.fromLTRB(24, 12, 24, 14),
                              decoration: BoxDecoration(
                                color: scheme.surface.withValues(alpha: .92),
                                border: Border(
                                    top: BorderSide(
                                        color: scheme.outlineVariant
                                            .withValues(alpha: .6))),
                              ),
                              child: SizedBox(
                                height: 56,
                                child: FilledButton(
                                  key: const ValueKey('slip-step-next'),
                                  onPressed: widget.onNext,
                                  style: FilledButton.styleFrom(
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(18)),
                                  ),
                                  child: Text(T.get('obContinue'),
                                      style: const TextStyle(fontSize: 16)),
                                ),
                              ),
                            ),
                        ],
                      ),
          )),
        ));
  }
}
