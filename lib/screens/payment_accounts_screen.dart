import '../widgets/pattern_background.dart';
import '../widgets/safe_sheet.dart';
import 'package:flutter/material.dart';
import '../widgets/content_width.dart';
import 'package:intl/intl.dart';

import '../models/payment_account.dart';
import '../services/balance_fill_service.dart';
import '../services/guest_service.dart';
import '../services/payment_account_store.dart';
import '../services/slips/slip_reader_service.dart';
import '../utils/account_style.dart';
import '../utils/l10n.dart';
import '../utils/readable.dart';
import '../utils/money.dart';
import '../onboarding/onboarding_state.dart';
import '../onboarding/onboarding_widgets.dart';
import 'slip_import_screen.dart';
import '../onboarding/steps/payment_sheet.dart';
import '../widgets/coach_tour.dart';
import '../widgets/page_hint.dart';
import '../widgets/scramble_text.dart';
import '../widgets/sheet_widgets.dart';

/// Settings screen for the payment accounts created during onboarding:
/// add, edit type/provider, audited balance adjustments and history.
/// Account names are locked after creation because transactions reference
/// them by name.
class PaymentAccountsScreen extends StatefulWidget {
  const PaymentAccountsScreen({super.key});

  @override
  State<PaymentAccountsScreen> createState() => _PaymentAccountsScreenState();
}

class _PaymentAccountsScreenState extends State<PaymentAccountsScreen> {
  List<PaymentAccount> _accounts = [];
  List<BalanceAdjustment> _ledger = [];
  Map<String, int> _icons = {};
  Map<String, int> _colors = {};
  List<String> _legacyNames = [];
  Map<String, int> _legacyBalances = {};

  /// Each account's balance now (typed balance plus everything after it),
  /// the same figure the main page shows; until it is read, the typed one.
  Map<String, int> _now = {};
  int _balanceOf(PaymentAccount a) => _now[a.id] ?? a.referenceBalanceSatang;
  bool _loading = true;
  String? _error;

  // What the page's first-run tour points at.
  final _tourActionsKey = GlobalKey();
  final _tourAddKey = GlobalKey();

  /// The first card on screen (its buttons are what the tour shows).
  PaymentAccount? get _firstShown {
    for (final t in PaymentAccountType.values) {
      for (final a in _accounts) {
        if (a.type == t) return a;
      }
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _load().then((_) {
      if (!mounted) return;
      Future.delayed(const Duration(milliseconds: 600), () {
        if (!mounted) return;
        CoachTour.maybeShow(context, id: 'accounts', steps: [
          CoachStep(
              target: _tourActionsKey,
              icon: Icons.touch_app_rounded,
              title: T.get('tourAccActionsTitle'),
              text: T.get('tourAccActions')),
          CoachStep(
              target: _tourAddKey,
              icon: Icons.add_card_rounded,
              title: T.get('tourAccAddTitle'),
              text: T.get('tourAccAdd')),
        ]);
      });
    });
  }

  Future<void> _load() async {
    final accounts = await PaymentAccountStore.load();
    final ledger = await PaymentAccountStore.loadLedger();
    final styles = await PaymentAccountStore.loadStyles();
    final legacy = await PaymentAccountStore.loadLegacyOnlyNames();
    final legacyBalances =
        await PaymentAccountStore.loadLegacyBalances(legacy.toSet());
    if (mounted) {
      setState(() {
        _accounts = accounts;
        _ledger = ledger;
        _icons = styles.icons;
        _colors = styles.colors;
        _legacyNames = legacy;
        _legacyBalances = legacyBalances;
        _loading = false;
      });
    }
    // Also brings each account's carried-balance entry up to date, so this
    // page and the main page always agree.
    final now = await BalanceFillService.balancesNow(accounts);
    if (mounted) setState(() => _now = now);
  }

  String? _validate({
    required String name,
    required String balanceText,
    required PaymentAccountType type,
    String? editingId,
    bool allowNegative = false,
  }) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'obPaymentNameEmpty';
    if (trimmed.runes.length > 30) return 'obPaymentNameLong';
    if (trimmed == PaymentAccountStore.reservedName) {
      return 'obPaymentNameReserved';
    }
    if (_accounts.any((a) =>
        a.id != editingId && a.name.toLowerCase() == trimmed.toLowerCase())) {
      return 'obPaymentNameDuplicate';
    }
    return Money.parse(balanceText, allowNegative: allowNegative) == null
        ? 'obBalanceInvalid'
        : null;
  }

  Future<void> _save(List<PaymentAccount> next) async {
    try {
      await PaymentAccountStore.saveAccounts(next);
      await _load();
    } catch (_) {
      if (mounted) setState(() => _error = 'obSaveFailed');
    }
  }

  Future<void> _add() async {
    final d = await showPaymentSheet(context, validator: _validate);
    if (d == null) return;
    final account = PaymentAccount(
      id: d.id,
      ownerScope: GuestService.workspaceScope,
      type: d.type,
      name: d.name,
      bankName: d.bankName,
      referenceBalanceSatang: d.balanceSatang,
      referenceAt: DateTime.now(),
    );
    await _save([..._accounts, account]);
    await PaymentAccountStore.saveStyle(d.name,
        iconCode: d.iconCode, colorValue: d.colorValue);
    await _load();
    // The typed balance shows on the main page as one "carried balance"
    // entry, which the user can split up later.
    await BalanceFillService.syncAll([account]);
    if (!mounted) return;
    if (SlipReaderService.supported) await _offerSlipUpload(account);
  }

  /// After a hand-made account: offer to read its slips, then work out the
  /// income/spending they do not show (see [BalanceFillService]).
  Future<void> _offerSlipUpload(PaymentAccount account) async {
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.receipt_long_rounded, size: 32),
        title: Text(account.name),
        content: Text(T.get('uploadSlipsAsk')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(T.get('uploadSlipsLater'))),
          FilledButton.icon(
              onPressed: () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.upload_rounded),
              label: Text(T.get('uploadSlipsForAccount'))),
        ],
      ),
    );
    if (go == true && mounted) await _uploadSlips(account);
  }

  Future<void> _uploadSlips(PaymentAccount account) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => SlipImportScreen(forAccount: account)));
    if (mounted) await _load();
  }

  /// An old payment name becomes a real account of the same name, so the
  /// transactions already recorded under it stay attached.
  Future<void> _adopt(String name) async {
    final d = await showPaymentSheet(
      context,
      initial: PaymentDraft(
        id: PaymentAccountStore.newId('acc'),
        type: PaymentAccountType.bank,
        name: name,
        // The balance the old account already had, from its transactions.
        balanceSatang: _legacyBalances[name] ?? 0,
      ),
      // The balance it already had from its transactions may be negative.
      validator: ({
        required String name,
        required String balanceText,
        required PaymentAccountType type,
        String? editingId,
      }) =>
          _validate(
              name: name,
              balanceText: balanceText,
              type: type,
              editingId: editingId,
              allowNegative: true),
      allowNegative: true,
      lockName: true,
    );
    if (d == null) return;
    await _save([
      ..._accounts,
      PaymentAccount(
        id: d.id,
        ownerScope: GuestService.workspaceScope,
        type: d.type,
        name: d.name,
        bankName: d.bankName,
        referenceBalanceSatang: d.balanceSatang,
        referenceAt: DateTime.now(),
      ),
    ]);
    await PaymentAccountStore.saveStyle(d.name,
        iconCode: d.iconCode, colorValue: d.colorValue);
    await _load();
    await BalanceFillService.syncAll(
        _accounts.where((a) => a.id == d.id).toList());
  }

  /// Moves an account within its group; the dashboard follows this order.
  Future<void> _reorder(
      PaymentAccountType type, int oldIndex, int newIndex) async {
    final group = [
      for (final a in _accounts)
        if (a.type == type) a
    ];
    final moved = group.removeAt(oldIndex);
    // onReorderItem already reports the index after the removal.
    group.insert(newIndex, moved);
    final next = <PaymentAccount>[];
    for (final t in PaymentAccountType.values) {
      next.addAll(t == type ? group : _accounts.where((a) => a.type == t));
    }
    await _save(next);
  }

  final Map<String, GlobalKey> _cardKeys = {};

  Future<void> _edit(PaymentAccount a) async {
    // The card glides up to the top first, so the sheet opens beneath it
    // instead of the page jumping.
    final ctx = _cardKeys[a.id]?.currentContext;
    if (ctx != null) {
      await Scrollable.ensureVisible(ctx,
          alignment: 0.03,
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeInOutCubic);
    }
    if (!mounted) return;
    final d = await showPaymentSheet(
      context,
      initial: PaymentDraft(
          id: a.id,
          type: a.type,
          name: a.name,
          bankName: a.bankName,
          balanceSatang: a.referenceBalanceSatang,
          iconCode: _icons[a.name],
          colorValue: _colors[a.name]),
      // The balance is edited here too (it may be negative); a change is
      // recorded through the audited adjustment right after saving.
      validator: ({
        required String name,
        required String balanceText,
        required PaymentAccountType type,
        String? editingId,
      }) =>
          _validate(
              name: name,
              balanceText: balanceText,
              type: type,
              editingId: editingId,
              allowNegative: true),
      allowNegative: true,
      lockName: true,
    );
    if (d == null) return;
    await PaymentAccountStore.saveStyle(a.name,
        iconCode: d.iconCode, colorValue: d.colorValue);
    await _save([
      for (final x in _accounts)
        x.id == a.id
            ? PaymentAccount(
                id: x.id,
                ownerScope: x.ownerScope,
                type: d.type,
                name: x.name,
                bankName: d.bankName,
                accountSuffix: x.accountSuffix,
                referenceBalanceSatang: x.referenceBalanceSatang,
                referenceAt: x.referenceAt,
                createdFromSlip: x.createdFromSlip,
                historyComplete: x.historyComplete,
              )
            : x,
    ]);
    if (d.balanceSatang != a.referenceBalanceSatang && mounted) {
      final current =
          _accounts.firstWhere((x) => x.id == a.id, orElse: () => a);
      final updated = await showBalanceAdjustSheet(context, current,
          initialBalanceSatang: d.balanceSatang);
      if (updated != null) {
        await _load();
        // The main page follows the new balance.
        await BalanceFillService.syncAll([updated]);
      }
    }
  }

  Future<void> _delete(PaymentAccount a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(a.name),
        content: ScrambleText(T.get('obDeleteAccountConfirm')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: ScrambleText(T.get('obCancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: ScrambleText(T.get('obDelete'))),
        ],
      ),
    );
    if (ok == true) await _save(_accounts.where((x) => x.id != a.id).toList());
  }

  void _history(PaymentAccount a) {
    final entries = _ledger.where((e) => e.accountId == a.id).toList()
      ..sort((x, y) => y.createdAt.compareTo(x.createdAt));
    showSafeSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          children: [
            SheetHeader(
              icon: Icons.history_rounded,
              title: T.get('obAdjustHistory'),
              subtitle: a.name,
            ),
            for (final e in entries)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                    '${Money.format(e.previousBalanceSatang)} → ${Money.format(e.newBalanceSatang, withSymbol: true)}'),
                subtitle: Text(
                    '${T.get(e.kind == BalanceAdjustmentKind.opening ? 'obAdjustOpening' : 'obAdjustManual')}'
                    ' · ${DateFormat('d MMM y HH:mm').format(e.effectiveAt)}'
                    '${e.reason.isEmpty ? '' : '\n${e.reason}'}'),
                isThreeLine: e.reason.isNotEmpty,
              ),
          ],
        ),
      ),
    );
  }

  Widget _summary(ColorScheme scheme) {
    final total = _accounts.fold<int>(0, (t, a) => t + _balanceOf(a));
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          colors: [
            Readable.underWhite(scheme.primary),
            Readable.underWhite(scheme.tertiary),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
              color: scheme.primary.withValues(alpha: .28),
              blurRadius: 18,
              offset: const Offset(0, 8)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(T.get('balance'),
              style: TextStyle(
                  color: scheme.onPrimary.withValues(alpha: .85),
                  fontSize: 13)),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(Money.format(total, withSymbol: true),
                style: TextStyle(
                    color: scheme.onPrimary,
                    fontSize: 30,
                    fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in PaymentAccountType.values)
              if (_accounts.any((a) => a.type == t))
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .18),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(iconForAccountType(t),
                        size: 14, color: scheme.onPrimary),
                    const SizedBox(width: 6),
                    Text(
                        '${_groupTitle(t)} ${_accounts.where((a) => a.type == t).length}',
                        style: TextStyle(
                            color: scheme.onPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w700)),
                  ]),
                ),
          ]),
        ],
      ),
    );
  }

  String _groupTitle(PaymentAccountType t) => switch (t) {
        PaymentAccountType.bank => T.get('obGroupBanks'),
        PaymentAccountType.eWallet => T.get('obGroupWallets'),
        PaymentAccountType.cash => labelForAccountType(t),
      };

  Widget _groupHeader(PaymentAccountType t, List<PaymentAccount> items) {
    final tint = accountColor(t, null);
    final sub = items.fold<int>(0, (s, a) => s + _balanceOf(a));
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 4, 2, 10),
      child: Row(children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: tint.withValues(alpha: .14),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(iconForAccountType(t), size: 18, color: tint),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text('${_groupTitle(t)} · ${items.length}',
              style:
                  const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        ),
        Text(Money.format(sub, withSymbol: true),
            style: TextStyle(
                fontWeight: FontWeight.w800, fontSize: 14, color: tint)),
      ]),
    );
  }

  Widget _accountTile(PaymentAccount a) {
    final custom = _colors[a.name];
    return Column(
      key: _cardKeys.putIfAbsent(a.id, GlobalKey.new),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AccountCard(
          type: a.type,
          name: a.name,
          bank: a.bankName,
          colorOverride: custom == null ? null : Color(custom),
          iconOverride: accountIconFromCode(_icons[a.name]),
          balanceText: Money.format(_balanceOf(a), withSymbol: true),
          // Where the figure comes from: the balance typed on a date, plus
          // what happened since. An account whose history may be incomplete
          // says so on its own card.
          footer:
              '${T.get('accTypedBalance').replaceAll('{amount}', Money.format(a.referenceBalanceSatang, withSymbol: true)).replaceAll('{date}', DateFormat('d MMM y').format(a.referenceAt))}'
              '${a.historyComplete ? '' : ' · ${T.get('obEstimated')}'}',
          actionsKey: a.id == _firstShown?.id ? _tourActionsKey : null,
          onTap: () => _edit(a),
          // One row at the card's top right: upload slips, edit, history,
          // delete.
          actions: [
            if (SlipReaderService.supported)
              _cardIcon(Icons.upload_file_rounded, 'uploadSlipsForAccount',
                  () => _uploadSlips(a)),
            _cardIcon(Icons.edit_rounded, 'obEdit', () => _edit(a)),
            _cardIcon(
                Icons.history_rounded, 'obAdjustHistory', () => _history(a)),
            _cardIcon(
                Icons.delete_outline_rounded, 'obDelete', () => _delete(a)),
          ],
        ),
        const SizedBox(height: 14),
      ],
    );
  }

  Widget _cardIcon(IconData icon, String key, VoidCallback onTap) =>
      CardAction(icon: icon, tooltip: T.get(key), onPressed: onTap);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PatternBackground(
        pattern: BgPattern.circuit,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(title: ScrambleText(T.get('managePayments'))),
          floatingActionButton: FloatingActionButton.extended(
            key: _tourAddKey,
            onPressed: _add,
            icon: const Icon(Icons.add_rounded),
            label: ScrambleText(T.get('obAddAccount')),
          ),
          body: ContentWidth(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: EdgeInsets.fromLTRB(16, 16, 16,
                          96 + MediaQuery.paddingOf(context).bottom),
                      children: [
                        if (_error != null)
                          ScrambleText(T.get(_error!),
                              style: TextStyle(color: scheme.error)),
                        if (_accounts.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 48),
                            child: Center(
                                child: ScrambleText(T.get('obNoAccounts'))),
                          )
                        else ...[
                          // The page's one hint, right under its title.
                          PageHint(T.get('obReorderHint')),
                          _summary(scheme),
                          const SizedBox(height: 4),
                        ],
                        for (final t in PaymentAccountType.values)
                          if (_accounts.any((a) => a.type == t)) ...[
                            _groupHeader(t, [
                              for (final a in _accounts)
                                if (a.type == t) a
                            ]),
                            ReorderableListView(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              buildDefaultDragHandles: false,
                              onReorderItem: (o, n) => _reorder(t, o, n),
                              children: [
                                for (final (i, a) in [
                                  for (final a in _accounts)
                                    if (a.type == t) a
                                ].indexed)
                                  ReorderableDelayedDragStartListener(
                                    key: ValueKey(a.id),
                                    index: i,
                                    child: _accountTile(a),
                                  ),
                              ],
                            ),
                          ],
                        if (_legacyNames.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(2, 4, 2, 10),
                            child: ScrambleText(T.get('obLegacyNames'),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800, fontSize: 15)),
                          ),
                          for (final name in _legacyNames)
                            Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              child: ListTile(
                                leading: const CircleAvatar(
                                    child: Icon(Icons.payments_rounded)),
                                title: Text(name,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700)),
                                subtitle: _legacyBalances.containsKey(name)
                                    ? Text(
                                        '${T.get('obLegacyBalance')} ${Money.format(_legacyBalances[name]!, withSymbol: true)}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis)
                                    : null,
                                trailing: const Icon(
                                    Icons.add_circle_outline_rounded),
                                onTap: () => _adopt(name),
                              ),
                            ),
                        ],
                      ],
                    )),
        ));
  }
}

/// Manual balance adjustment: new balance + mandatory reason + effective
/// date. Always appends to the audit ledger; never overwrites history.
Future<PaymentAccount?> showBalanceAdjustSheet(
    BuildContext context, PaymentAccount account,
    {int? initialBalanceSatang}) {
  return showSafeSheet<PaymentAccount>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _AdjustSheet(
        account: account, initialBalanceSatang: initialBalanceSatang),
  );
}

class _AdjustSheet extends StatefulWidget {
  const _AdjustSheet({required this.account, this.initialBalanceSatang});
  final PaymentAccount account;
  final int? initialBalanceSatang;

  @override
  State<_AdjustSheet> createState() => _AdjustSheetState();
}

class _AdjustSheetState extends State<_AdjustSheet> {
  late final _balance = TextEditingController(
      text: Money.format(widget.initialBalanceSatang ??
              widget.account.referenceBalanceSatang)
          .replaceAll(',', ''));
  final _reason = TextEditingController();
  DateTime _at = DateTime.now();
  String? _balanceError;
  String? _reasonError;
  bool _saving = false;

  @override
  void dispose() {
    _balance.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final satang = Money.parse(_balance.text, allowNegative: true);
    setState(() {
      _balanceError = satang == null ? T.get('obBalanceInvalid') : null;
      _reasonError =
          _reason.text.trim().isEmpty ? T.get('obAdjustReasonRequired') : null;
    });
    if (satang == null || _reason.text.trim().isEmpty || _saving) return;
    setState(() => _saving = true);
    try {
      final updated = await PaymentAccountStore.adjustBalance(
        account: widget.account,
        newBalanceSatang: satang,
        reason: _reason.text,
        effectiveAt: _at,
      );
      if (mounted) Navigator.pop(context, updated);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _reasonError = T.get('obSaveFailed');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          24, 0, 24, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetHeader(
              icon: Icons.tune_rounded,
              title: T.get('obAdjustBalance'),
              subtitle: widget.account.name,
            ),
            TextField(
              controller: _balance,
              keyboardType: const TextInputType.numberWithOptions(
                  decimal: true, signed: true),
              decoration: obDecoration(T.get('obAdjustNewBalance'),
                  error: _balanceError),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _reason,
              maxLength: 120,
              decoration: obDecoration(T.get('obAdjustReason'),
                  error: _reasonError, hint: T.get('obReasonHint')),
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.event_rounded),
              label: Text(
                  '${T.get('obAdjustDate')}: ${DateFormat('d MMM y HH:mm').format(_at)}'),
              onPressed: () async {
                final d = await showDatePicker(
                    context: context,
                    initialDate: _at,
                    firstDate: DateTime(2000),
                    lastDate: DateTime.now());
                if (d == null || !context.mounted) return;
                final t = await showTimePicker(
                    context: context, initialTime: TimeOfDay.fromDateTime(_at));
                final picked = DateTime(d.year, d.month, d.day,
                    t?.hour ?? _at.hour, t?.minute ?? _at.minute);
                setState(() => _at =
                    picked.isAfter(DateTime.now()) ? DateTime.now() : picked);
              },
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _submit,
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : ScrambleText(T.get('save')),
            ),
          ],
        ),
      ),
    );
  }
}
