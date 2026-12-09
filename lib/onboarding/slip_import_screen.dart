import '../widgets/safe_sheet.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kDebugMode;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/payment_account.dart';
import '../models/transaction_model.dart';
import '../services/balance_fill_service.dart';
import '../services/bank_logo_detector.dart';
import '../services/duplicate_detector.dart';
import '../services/guest_service.dart';
import '../services/payment_account_store.dart';
import '../services/slip_image_store.dart';
import '../services/slip_import_planner.dart';
import '../services/slip_party_extractor.dart';
import '../services/slip_reader_service.dart';
import '../services/smart_memory_service.dart';
import '../utils/l10n.dart';
import '../utils/money.dart';
import '../widgets/pen_writing_loader.dart';
import 'onboarding_config.dart';
import 'onboarding_state.dart';
import 'slip_preview.dart';
import '../widgets/pattern_background.dart';
import 'steps/payment_sheet.dart';
import 'onboarding_widgets.dart';
import 'slip_permission_panel.dart';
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
  });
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

class _SlipImportScreenState extends State<SlipImportScreen> {
  final _items = <_Item>[];

  /// With results on screen the scan options fold away; this opens them.
  bool _scanOpen = false;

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
  DateTimeRange? _customRange;
  String? _scanNote;
  int _total = 0;

  @override
  void initState() {
    super.initState();
    _load();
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
    if (mounted) setState(() => _loading = false);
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
    final picked = await ImagePicker().pickMultiImage(limit: 20);
    if (picked.isEmpty) return;
    await _processPaths([for (final x in picked) (x.path, null)]);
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
    }
    if (mounted) setState(() => _scanNote = null);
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
    var keepNewFrom = item.newFrom != null && from == null;
    var keepNewTo = item.newTo != null && to == null;
    String? err;

    final ok = await showSafeSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setLocal) {
        Widget accountPicker(
            String label,
            PaymentAccount? value,
            NewAccountProposal? proposal,
            bool keepNew,
            void Function(PaymentAccount?, bool) set) {
          return DropdownButtonFormField<String>(
            key: ValueKey('$label|${value?.id}|$keepNew|${_accounts.length}'),
            initialValue: value?.id ?? (keepNew ? '__new__' : '__none__'),
            decoration: obDecoration(label),
            items: [
              const DropdownMenuItem(
                  value: '__none__',
                  child: Text(PaymentAccountStore.reservedName)),
              for (final a in _accounts)
                DropdownMenuItem(value: a.id, child: Text(a.name)),
              if (proposal != null)
                DropdownMenuItem(
                    value: '__new__',
                    child: Text(
                        '${T.get('obImportNewAccount')}: ${proposal.bankName}')),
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
                  if (made != null) set(made, false);
                });
                return;
              }
              setLocal(() {
                if (v == '__new__') {
                  set(null, true);
                } else if (v == '__none__' || v == null) {
                  set(null, false);
                } else {
                  set(_accounts.firstWhere((a) => a.id == v), false);
                }
              });
            },
          );
        }

        return Padding(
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
                      SegmentedButton<SlipKind>(
                        showSelectedIcon: false,
                        segments: [
                          ButtonSegment(
                              value: SlipKind.expense,
                              label: ScrambleText(T.get('expense'))),
                          ButtonSegment(
                              value: SlipKind.income,
                              label: ScrambleText(T.get('income'))),
                          ButtonSegment(
                              value: SlipKind.transfer,
                              label: ScrambleText(T.get('transfer'))),
                        ],
                        selected: {kind},
                        onSelectionChanged: (s) => setLocal(() {
                          kind = s.first;
                          if (kind != SlipKind.transfer) {
                            category = _defaultCategory(kind);
                          }
                        }),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: amount,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 30, fontWeight: FontWeight.w800),
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration:
                            obDecoration(T.get('amountLabel'), error: err)
                                .copyWith(prefixText: '${Money.symbol} '),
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
                              setLocal(() => at = DateTime(
                                  d.year, d.month, d.day, at.hour, at.minute));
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
                              setLocal(() => at = DateTime(
                                  at.year, at.month, at.day, t.hour, t.minute));
                            },
                          ),
                        ),
                      ]),
                      const SizedBox(height: 12),
                      if (kind != SlipKind.income)
                        accountPicker(T.get('obFromAccount'), from,
                            item.plan.newFromAccount, keepNewFrom, (a, n) {
                          from = a;
                          keepNewFrom = n;
                        }),
                      if (kind == SlipKind.transfer) const SizedBox(height: 12),
                      if (kind != SlipKind.expense)
                        accountPicker(T.get('obToAccount'), to,
                            item.plan.newToAccount, keepNewTo, (a, n) {
                          to = a;
                          keepNewTo = n;
                        }),
                      if (kind != SlipKind.transfer) ...[
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue:
                              _categories.contains(category) ? category : null,
                          decoration: obDecoration(T.get('categoryLabel')),
                          items: [
                            for (final c in _categories)
                              DropdownMenuItem(value: c, child: Text(c)),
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
                        decoration: obDecoration(T.get('transactionReference'))
                            .copyWith(
                                prefixIcon: const Icon(Icons.tag_rounded)),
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
                    child: ScrambleText(T.get('save')),
                  ),
                ),
              ]),
            ],
          ),
        );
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
          ..newFrom = keepNewFrom ? item.plan.newFromAccount : null
          ..newTo = keepNewTo ? item.plan.newToAccount : null
          ..edited = true
          ..selected = true;
      });
    }
    amount.dispose();
    title.dispose();
    reference.dispose();
  }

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

  Future<PaymentAccount?> _askNewAccount(
      NewAccountProposal p, List<PaymentAccount> taken) async {
    var name = p.bankName;
    if (taken.any((a) => a.name.toLowerCase() == name.toLowerCase()) &&
        (p.accountSuffix ?? '').isNotEmpty) {
      name = '${p.bankName} ${p.accountSuffix}';
    }
    final nameC = TextEditingController(text: name);
    final balC = TextEditingController();
    String? err;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: ScrambleText(T.get('obNewAccountTitle')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ScrambleText(T.get('obNewAccountDesc')),
                const SizedBox(height: 12),
                TextField(
                    controller: nameC,
                    maxLength: 30,
                    decoration: obDecoration(T.get('obAccountName'))),
                TextField(
                  controller: balC,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: obDecoration(T.get('obBalanceLabel'),
                      error: err,
                      hint: T.get('obBalanceHint'),
                      helper: T.get('obBalanceHelp')),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: ScrambleText(T.get('obCancel'))),
            FilledButton(
              onPressed: () {
                final n = nameC.text.trim();
                if (n.isEmpty ||
                    n == PaymentAccountStore.reservedName ||
                    taken.any((a) => a.name.toLowerCase() == n.toLowerCase())) {
                  setLocal(() => err = T.get('obPaymentNameDuplicate'));
                } else if (Money.parse(balC.text) == null) {
                  setLocal(() => err = T.get('obBalanceInvalid'));
                } else {
                  Navigator.pop(ctx, true);
                }
              },
              child: ScrambleText(T.get('obConfirm')),
            ),
          ],
        ),
      ),
    );
    final account = ok == true
        ? PaymentAccount(
            id: PaymentAccountStore.newId('acc'),
            ownerScope: GuestService.workspaceScope,
            type: p.type,
            name: nameC.text.trim(),
            bankName: p.bankName,
            accountSuffix: p.accountSuffix,
            referenceBalanceSatang: Money.parse(balC.text)!,
            referenceAt: DateTime.now(),
            createdFromSlip: true,
          )
        : null;
    nameC.dispose();
    balC.dispose();
    return account;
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
      // 1. Create proposed accounts (user reviews name + balance first).
      final created = <String, PaymentAccount>{};
      var all = [..._accounts];
      for (final item in chosen) {
        for (final p
            in [item.newFrom, item.newTo].whereType<NewAccountProposal>()) {
          final key = '${p.bankName}|${p.accountSuffix ?? ''}';
          if (created.containsKey(key)) continue;
          final account = await _askNewAccount(p, all);
          if (account == null) return; // user cancelled: save nothing
          created[key] = account;
          all = [...all, account];
        }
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
    final (label, color) = switch (p.status) {
      SlipStatus.duplicate => (T.get('obImportDuplicate'), scheme.outline),
      SlipStatus.notSlip => (T.get('obImportNotSlip'), scheme.outline),
      SlipStatus.needsReview when !item.edited => (
          T.get('obImportNeedsReview'),
          Colors.orange.shade800
        ),
      _ => (T.get('obImportReady'), scheme.primary),
    };
    final reasons = item.edited ? const <ReviewReason>{} : p.reviewReasons;
    final (kindKey, kindIcon, kindColor) = switch (item.kind) {
      SlipKind.transfer => (
          'obTxTransfer',
          Icons.swap_horiz_rounded,
          Colors.blue
        ),
      SlipKind.income => ('income', Icons.south_west_rounded, Colors.green),
      SlipKind.expense => ('expense', Icons.north_east_rounded, Colors.red),
    };
    final picked = item.selected && !item.skipped;
    final bankColor = accountColor(PaymentAccountType.bank, p.issuerBank);
    // Who the money went to (or came from): the other party, not the user.
    final other = item.kind == SlipKind.income ? p.sender : p.recipient;

    Widget pill(IconData icon, String text, Color tint) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: tint.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 13, color: tint),
            const SizedBox(width: 4),
            Flexible(
              child: Text(text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600, color: tint)),
            ),
          ]),
        );

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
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
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 4, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SlipThumb(path: item.imagePath, bank: p.issuerBank, size: 56),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.amountSatang == null
                            ? '-'
                            : Money.format(item.amountSatang!,
                                withSymbol: true),
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 3),
                      Row(children: [
                        Icon(kindIcon, size: 14, color: kindColor),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            '${T.get(kindKey)} · ${DateFormat('d MMM y HH:mm').format(item.at)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 12.5, color: scheme.onSurfaceVariant),
                          ),
                        ),
                      ]),
                      if (p.issuerBank != null) ...[
                        const SizedBox(height: 3),
                        Row(children: [
                          Icon(Icons.account_balance_rounded,
                              size: 13, color: bankColor),
                          const SizedBox(width: 4),
                          Text(p.issuerBank!,
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: bankColor)),
                        ]),
                      ],
                    ],
                  ),
                ),
                if (!item.skipped)
                  Column(children: [
                    Checkbox(
                      value: item.selected,
                      onChanged: item.amountSatang == null
                          ? null
                          : (v) => setState(() => item.selected = v ?? false),
                    ),
                    IconButton(
                      tooltip: T.get('obEdit'),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _edit(item),
                      icon: const Icon(Icons.edit_rounded, size: 20),
                    ),
                  ]),
              ]),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (reasons.isEmpty)
                    pill(
                        switch (p.status) {
                          SlipStatus.duplicate => Icons.content_copy_rounded,
                          SlipStatus.notSlip => Icons.block_rounded,
                          _ => Icons.check_circle_outline_rounded,
                        },
                        label,
                        color),
                  if (!item.skipped) ...[
                    if (item.kind != SlipKind.income)
                      pill(
                          Icons.logout_rounded,
                          _accountText(item.from, item.newFrom),
                          scheme.onSurfaceVariant),
                    if (item.kind != SlipKind.expense)
                      pill(
                          Icons.login_rounded,
                          _accountText(item.to, item.newTo),
                          scheme.onSurfaceVariant),
                    if ((other ?? '').trim().isNotEmpty)
                      pill(Icons.person_outline_rounded, other!.trim(),
                          scheme.onSurfaceVariant),
                  ],
                ],
              ),
              if (item.reference.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(children: [
                    Icon(Icons.tag_rounded,
                        size: 13, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(item.reference,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 12, color: scheme.onSurfaceVariant)),
                    ),
                  ]),
                ),
              if (reasons.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final r in reasons)
                      pill(
                          Icons.warning_amber_rounded,
                          T.get(switch (r) {
                            ReviewReason.missingAmount =>
                              'obReasonMissingAmount',
                            ReviewReason.missingTime => 'obReasonMissingTime',
                            ReviewReason.noReference => 'obReasonNoReference',
                            ReviewReason.directionUnknown =>
                              'obReasonDirection',
                            ReviewReason.accountUnknown => 'obReasonAccount',
                            ReviewReason.possibleDuplicate =>
                              'obReasonPossibleDuplicate',
                          }),
                          Colors.orange.shade800),
                  ]),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Counts and bulk actions above the folders, so many slips can be handled
  /// at once: select every slip that is ready, or clear the selection.
  Widget _summaryBar() {
    final scheme = Theme.of(context).colorScheme;
    final live = _items.where((i) => !i.skipped).toList();
    if (live.isEmpty) return const SizedBox.shrink();
    final ready = live
        .where((i) =>
            i.amountSatang != null &&
            (i.plan.status == SlipStatus.ready || i.edited))
        .toList();
    final review = live.length - ready.length;
    final picked = live.where((i) => i.selected).length;
    Widget count(IconData icon, String text, Color tint) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: tint),
            const SizedBox(width: 4),
            Text(text,
                style: TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w700, color: tint)),
          ],
        );
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
        child: Row(
          children: [
            Expanded(
              child: Wrap(spacing: 14, runSpacing: 4, children: [
                count(Icons.check_circle_outline_rounded, '${ready.length}',
                    scheme.primary),
                if (review > 0)
                  count(Icons.error_outline_rounded, '$review',
                      Colors.orange.shade800),
              ]),
            ),
            IconButton(
              tooltip: T.get('obSelectReady'),
              onPressed: ready.isEmpty
                  ? null
                  : () => setState(() {
                        for (final i in live) {
                          i.selected = ready.contains(i);
                        }
                      }),
              icon: const Icon(Icons.done_all_rounded),
            ),
            IconButton(
              tooltip: T.get('obClearSelection'),
              onPressed: picked == 0
                  ? null
                  : () => setState(() {
                        for (final i in live) {
                          i.selected = false;
                        }
                      }),
              icon: const Icon(Icons.deselect_rounded),
            ),
          ],
        ),
      ),
    );
  }

  /// Read slips grouped into one folder per bank/app, biggest first;
  /// skipped items and non-slips share the last folder.
  List<Widget> _folders() {
    const skippedKey = ' skipped';
    const otherKey = ' other';
    final groups = <String, List<_Item>>{};
    for (final item in _items) {
      final key =
          item.skipped ? skippedKey : (item.plan.issuerBank ?? otherKey);
      groups.putIfAbsent(key, () => []).add(item);
    }
    final keys = groups.keys.toList()
      ..sort((a, b) {
        if (a == skippedKey) return 1;
        if (b == skippedKey) return -1;
        return groups[b]!.length.compareTo(groups[a]!.length);
      });
    final scheme = Theme.of(context).colorScheme;
    return [
      for (final key in keys)
        Card(
          clipBehavior: Clip.antiAlias,
          margin: const EdgeInsets.only(bottom: 12),
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              key: PageStorageKey('folder-$key'),
              initiallyExpanded: key != skippedKey && groups[key]!.length <= 10,
              tilePadding: const EdgeInsets.symmetric(horizontal: 14),
              leading: CircleAvatar(
                backgroundColor: key == skippedKey || key == otherKey
                    ? scheme.surfaceContainerHighest
                    : accountColor(PaymentAccountType.bank, key)
                        .withValues(alpha: .18),
                child: Icon(
                  key == skippedKey
                      ? Icons.block_rounded
                      : key == otherKey
                          ? Icons.folder_rounded
                          : Icons.folder_open_rounded,
                  color: key == skippedKey || key == otherKey
                      ? scheme.onSurfaceVariant
                      : accountColor(PaymentAccountType.bank, key),
                ),
              ),
              title: Text(
                key == skippedKey
                    ? T.get('obFolderSkipped')
                    : key == otherKey
                        ? T.get('obFolderOther')
                        : key,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text(
                '${groups[key]!.length} ${T.get('obFolderCount')}'
                '${key == skippedKey ? '' : ' · ${Money.format(groups[key]!.fold<int>(0, (total, i) => total + (i.amountSatang ?? 0)), withSymbol: true)}'}',
              ),
              childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              onExpansionChanged: (v) => setState(
                  () => v ? _openFolders.add(key) : _openFolders.remove(key)),
              // Closed folders build nothing; open ones page in 25 at a
              // time so a thousand slips never mount at once.
              children: !_openFolders.contains(key) &&
                      !(key != skippedKey && groups[key]!.length <= 10)
                  ? const []
                  : [
                      for (final item
                          in groups[key]!.take(_folderShown[key] ?? 25))
                        _card(item),
                      if (groups[key]!.length > (_folderShown[key] ?? 25))
                        TextButton.icon(
                          onPressed: () => setState(() => _folderShown[key] =
                              (_folderShown[key] ?? 25) + 25),
                          icon: const Icon(Icons.expand_more_rounded),
                          label: Text(
                              '${groups[key]!.length - (_folderShown[key] ?? 25)}'),
                        ),
                    ],
            ),
          ),
        ),
    ];
  }

  Widget _loaderWithCancel(Widget loader) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          loader,
          if (widget.onNext != null) ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: widget.onNext,
              icon: const Icon(Icons.arrow_forward_rounded),
              label: Text(T.get('obNext')),
            ),
          ],
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed:
                _cancelRead ? null : () => setState(() => _cancelRead = true),
            icon: const Icon(Icons.stop_circle_rounded),
            label: Text(T.get('obStopReading')),
          ),
        ],
      );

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

  Widget _scanCard(bool busy) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(Icons.document_scanner_rounded, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(T.get('obScanTitle'),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ]),
            const SizedBox(height: 4),
            Text(T.get('obScanHint'),
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final r in ScanRange.values)
                  ChoiceChip(
                    label: Text(_rangeLabel(r)),
                    selected: _range == r,
                    onSelected: busy
                        ? null
                        : (_) {
                            if (r == ScanRange.custom) {
                              _pickCustomRange();
                            } else {
                              setState(() => _range = r);
                            }
                          },
                  ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: busy
                    ? null
                    : () {
                        setState(() => _scanOpen = false);
                        _scanPhotos();
                      },
                icon: const Icon(Icons.search_rounded),
                label: Text(T.get('obScanStart')),
              ),
            ),
            if (_scanNote != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_scanNote!, style: const TextStyle(fontSize: 12)),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectable = _items
        .where((i) => i.selected && !i.skipped && i.amountSatang != null)
        .length;
    final busy = _reading || _saving || _loadFailed;
    return PatternBackground(
        pattern: BgPattern.grid,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            title: ScrambleText(T.get('obImportTitle')),
            leading: widget.onClose == null
                ? null
                : IconButton(
                    tooltip:
                        MaterialLocalizations.of(context).backButtonTooltip,
                    icon: const Icon(Icons.arrow_back_rounded),
                    onPressed: widget.onClose,
                  ),
          ),
          body: SafeArea(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _reading
                    ? Center(
                        child: _loaderWithCancel(PenWritingLoader(
                          label: T.get('obReadingSlips'),
                          progress: _total == 0 ? null : _done / _total,
                          detail: '$_done / $_total',
                        )),
                      )
                    : Column(
                        children: [
                          Expanded(
                            child: ListView(
                              padding: const EdgeInsets.all(16),
                              children: [
                                if (_items.isEmpty || _scanOpen) ...[
                                  OutlinedButton.icon(
                                    onPressed: busy ? null : _pickGallery,
                                    icon:
                                        const Icon(Icons.photo_library_rounded),
                                    label:
                                        ScrambleText(T.get('obGalleryImport')),
                                  ),
                                  const SizedBox(height: 12),
                                  _scanCard(busy),
                                ] else
                                  Row(children: [
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        onPressed: busy ? null : _pickGallery,
                                        icon: const Icon(
                                            Icons.photo_library_rounded),
                                        label: Text(T.get('obGalleryShort'),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: FilledButton.tonalIcon(
                                        onPressed: busy
                                            ? null
                                            : () => setState(
                                                () => _scanOpen = true),
                                        icon: const Icon(
                                            Icons.document_scanner_rounded),
                                        label: Text(T.get('obScanAgain'),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis),
                                      ),
                                    ),
                                  ]),
                                if (_error != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 12),
                                    child: Semantics(
                                      liveRegion: true,
                                      child: Row(children: [
                                        Expanded(
                                            child: ScrambleText(T.get(_error!),
                                                style: TextStyle(
                                                    color: Theme.of(context)
                                                        .colorScheme
                                                        .error))),
                                        if (_loadFailed)
                                          TextButton(
                                              onPressed: _load,
                                              child: ScrambleText(
                                                  T.get('obRetry'))),
                                      ]),
                                    ),
                                  ),
                                if (!SlipReaderService.supported)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 12),
                                    child: ScrambleText(
                                        T.get('slipOcrUnsupported')),
                                  ),
                                if (_items.isEmpty && !_reading)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 32),
                                    child: Center(
                                        child: ScrambleText(
                                            T.get('obImportNone'))),
                                  ),
                                if (_failed > 0)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Text(
                                        '${T.get('slipOcrFailed')}: $_failed'),
                                  ),
                                const SizedBox(height: 8),
                                _summaryBar(),
                                ..._folders(),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                            child: SizedBox(
                              width: double.infinity,
                              height: 52,
                              child: FilledButton(
                                onPressed: selectable == 0 || _saving
                                    ? null
                                    : _confirm,
                                child: _saving
                                    ? const SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2.5))
                                    : Text(
                                        '${T.get('obImportSave')} ($selectable)'),
                              ),
                            ),
                          ),
                          if (widget.onNext != null)
                            TextButton.icon(
                              onPressed: _saving ? null : widget.onNext,
                              icon: const Icon(Icons.arrow_forward_rounded,
                                  size: 18),
                              label: Text(T.get('obNext')),
                            ),
                        ],
                      ),
          ),
        ));
  }
}
