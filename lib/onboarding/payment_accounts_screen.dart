import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/payment_account.dart';
import '../services/guest_service.dart';
import '../services/payment_account_store.dart';
import '../utils/l10n.dart';
import '../utils/money.dart';
import 'onboarding_state.dart';
import 'onboarding_widgets.dart';
import 'steps/payment_sheet.dart';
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
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final accounts = await PaymentAccountStore.load();
    final ledger = await PaymentAccountStore.loadLedger();
    if (mounted) {
      setState(() {
        _accounts = accounts;
        _ledger = ledger;
        _loading = false;
      });
    }
  }

  String? _validate({
    required String name,
    required String balanceText,
    required PaymentAccountType type,
    String? editingId,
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
    return Money.parse(balanceText) == null ? 'obBalanceInvalid' : null;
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
  }

  Future<void> _edit(PaymentAccount a) async {
    final d = await showPaymentSheet(
      context,
      initial: PaymentDraft(
          id: a.id,
          type: a.type,
          name: a.name,
          bankName: a.bankName,
          balanceSatang: a.referenceBalanceSatang),
      validator: _validate,
      lockName: true,
      lockBalance: true,
    );
    if (d == null) return;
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
  }

  Future<void> _adjust(PaymentAccount a) async {
    final updated = await showBalanceAdjustSheet(context, a);
    if (updated != null) await _load();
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
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          children: [
            SheetHeader(
              icon: Icons.history,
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

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: ScrambleText(T.get('obSettingsAccounts'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: ScrambleText(T.get('obAddAccount')),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                if (_error != null)
                  ScrambleText(T.get(_error!),
                      style: TextStyle(color: scheme.error)),
                if (_accounts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 48),
                    child: Center(child: ScrambleText(T.get('obNoAccounts'))),
                  ),
                for (final a in _accounts)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            CircleAvatar(
                                child: Icon(iconForAccountType(a.type))),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(a.name,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 16)),
                                  Text(
                                      '${labelForAccountType(a.type)}${a.bankName == null ? '' : ' · ${a.bankName}'}'),
                                ],
                              ),
                            ),
                            Text(
                                Money.format(a.referenceBalanceSatang,
                                    withSymbol: true),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800, fontSize: 16)),
                          ]),
                          Text(
                              '${T.get('obBalanceAsOf')} ${DateFormat('d MMM y HH:mm').format(a.referenceAt)}',
                              style: Theme.of(context).textTheme.bodySmall),
                          if (!a.historyComplete)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(Icons.info_outline,
                                      size: 16, color: Colors.orange.shade800),
                                  const SizedBox(width: 6),
                                  Expanded(
                                      child: Text(
                                          '${T.get('obEstimated')}: ${T.get('obEstimatedHint')}',
                                          style:
                                              const TextStyle(fontSize: 12))),
                                ],
                              ),
                            ),
                          Wrap(spacing: 4, children: [
                            TextButton(
                                onPressed: () => _adjust(a),
                                child: ScrambleText(T.get('obAdjustBalance'))),
                            TextButton(
                                onPressed: () => _history(a),
                                child: ScrambleText(T.get('obAdjustHistory'))),
                            TextButton(
                                onPressed: () => _edit(a),
                                child: ScrambleText(T.get('obEdit'))),
                            TextButton(
                                onPressed: () => _delete(a),
                                child: ScrambleText(T.get('obDelete'))),
                          ]),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

/// Manual balance adjustment: new balance + mandatory reason + effective
/// date. Always appends to the audit ledger; never overwrites history.
Future<PaymentAccount?> showBalanceAdjustSheet(
    BuildContext context, PaymentAccount account) {
  return showModalBottomSheet<PaymentAccount>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _AdjustSheet(account: account),
  );
}

class _AdjustSheet extends StatefulWidget {
  const _AdjustSheet({required this.account});
  final PaymentAccount account;

  @override
  State<_AdjustSheet> createState() => _AdjustSheetState();
}

class _AdjustSheetState extends State<_AdjustSheet> {
  late final _balance = TextEditingController(
      text: Money.format(widget.account.referenceBalanceSatang)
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
    final satang = Money.parse(_balance.text);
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
              icon: Icons.tune,
              title: T.get('obAdjustBalance'),
              subtitle: widget.account.name,
            ),
            TextField(
              controller: _balance,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: obDecoration(T.get('obAdjustNewBalance'),
                  error: _balanceError),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _reason,
              maxLength: 120,
              decoration:
                  obDecoration(T.get('obAdjustReason'), error: _reasonError),
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.event),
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
