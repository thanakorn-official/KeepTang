import 'package:flutter/material.dart';

import '../../models/payment_account.dart';
import '../../services/payment_account_store.dart';
import '../../utils/l10n.dart';
import '../../utils/money.dart';
import '../onboarding_state.dart';
import '../onboarding_widgets.dart';
import '../../widgets/scramble_text.dart';

typedef PaymentValidator = String? Function({
  required String name,
  required String balanceText,
  required PaymentAccountType type,
  String? editingId,
});

/// Create / edit sheet for a payment account. Returns the resulting draft or
/// null when dismissed. The balance is mandatory (0 is allowed). When
/// [lockBalance] is true the balance is shown read-only (edit via audited
/// adjustment instead); when [lockName] is true the name cannot change.
Future<PaymentDraft?> showPaymentSheet(
  BuildContext context, {
  PaymentDraft? initial,
  required PaymentValidator validator,
  bool lockName = false,
  bool lockBalance = false,
}) {
  return showModalBottomSheet<PaymentDraft>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _PaymentSheet(
      initial: initial,
      validator: validator,
      lockName: lockName,
      lockBalance: lockBalance,
    ),
  );
}

class _PaymentSheet extends StatefulWidget {
  const _PaymentSheet({
    required this.initial,
    required this.validator,
    required this.lockName,
    required this.lockBalance,
  });
  final PaymentDraft? initial;
  final PaymentValidator validator;
  final bool lockName;
  final bool lockBalance;

  @override
  State<_PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends State<_PaymentSheet> {
  late PaymentAccountType _type =
      widget.initial?.type ?? PaymentAccountType.bank;
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _bank =
      TextEditingController(text: widget.initial?.bankName ?? '');
  late final _balance = TextEditingController(
      text: widget.initial == null
          ? ''
          : Money.format(widget.initial!.balanceSatang).replaceAll(',', ''));
  String? _error;
  late bool _nameTouched = widget.initial != null;

  @override
  void dispose() {
    _name.dispose();
    _bank.dispose();
    _balance.dispose();
    super.dispose();
  }

  void _pickBank(String bank) {
    setState(() {
      _bank.text = bank;
      // Follow the bank name until the user types their own account name.
      if (!_nameTouched && !widget.lockName) _name.text = bank;
      if (bank == 'TrueMoney' || bank == 'LINE Pay' || bank == 'ShopeePay') {
        _type = PaymentAccountType.eWallet;
      } else if (_type != PaymentAccountType.bank) {
        _type = PaymentAccountType.bank;
      }
    });
  }

  void _submit() {
    final error = widget.validator(
      name: _name.text,
      balanceText: _balance.text,
      type: _type,
      editingId: widget.initial?.id,
    );
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(
      context,
      PaymentDraft(
        id: widget.initial?.id ?? PaymentAccountStore.newId('acc'),
        type: _type,
        name: _name.text.trim(),
        // Cash accounts never carry a bank identity.
        bankName: _type == PaymentAccountType.cash || _bank.text.trim().isEmpty
            ? null
            : _bank.text.trim(),
        balanceSatang: Money.parse(_balance.text)!,
        createdFromSlip: widget.initial?.createdFromSlip ?? false,
      ),
    );
  }

  Widget _typeTile(PaymentAccountType t) {
    final scheme = Theme.of(context).colorScheme;
    final selected = _type == t;
    final color = accountColor(t, null);
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => setState(() {
            _type = t;
            if (t == PaymentAccountType.cash) _bank.clear();
          }),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: selected
                  ? color.withValues(alpha: .14)
                  : scheme.surfaceContainerLow,
              border: Border.all(
                  color: selected ? color : scheme.outlineVariant,
                  width: selected ? 2 : 1),
            ),
            child: Column(children: [
              Icon(iconForAccountType(t),
                  color: selected ? color : scheme.onSurfaceVariant),
              const SizedBox(height: 4),
              Text(labelForAccountType(t),
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w500)),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.of(context).viewInsets.bottom;
    final nameError = _error != null && _error!.startsWith('obPaymentName')
        ? T.get(_error!)
        : null;
    final balanceError = _error == 'obBalanceInvalid' ? T.get(_error!) : null;
    final bankText =
        _type == PaymentAccountType.cash ? null : _bank.text.trim();
    final satang = Money.parse(_balance.text) ?? 0;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + inset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ScrambleText(
              T.get(widget.initial == null ? 'obAddAccount' : 'obEditAccount'),
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 14),
            // Live preview of the card being built.
            AccountCard(
              type: _type,
              name: _name.text.trim().isEmpty
                  ? T.get('obAccountName')
                  : _name.text.trim(),
              bank: (bankText ?? '').isEmpty ? null : bankText,
              balanceText: Money.format(satang, withSymbol: true),
            ),
            Row(children: [
              for (final t in PaymentAccountType.values) ...[
                _typeTile(t),
                if (t != PaymentAccountType.values.last)
                  const SizedBox(width: 8),
              ],
            ]),
            if (_type != PaymentAccountType.cash) ...[
              const SizedBox(height: 14),
              ScrambleText(T.get('obBankName'),
                  style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final b in quickBanks)
                    ChoiceChip(
                      label: Text(b),
                      selected: _bank.text.trim() == b,
                      selectedColor:
                          accountColor(_type, b).withValues(alpha: .25),
                      onSelected: (_) => _pickBank(b),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _bank,
                maxLength: 30,
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() {}),
                decoration: obDecoration(T.get('obBankName')),
              ),
            ],
            const SizedBox(height: 4),
            TextField(
              controller: _name,
              enabled: !widget.lockName,
              maxLength: 30,
              textInputAction: TextInputAction.next,
              onChanged: (_) => setState(() => _nameTouched = true),
              decoration: obDecoration(T.get('obAccountName'),
                  error: nameError,
                  helper: widget.lockName ? T.get('obNameLocked') : null),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _balance,
              enabled: !widget.lockBalance,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              textInputAction: TextInputAction.done,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submit(),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              decoration: obDecoration(T.get('obBalanceLabel'),
                      error: balanceError, helper: T.get('obBalanceHelp'))
                  .copyWith(prefixText: '${Money.symbol} '),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                  onPressed: _submit, child: ScrambleText(T.get('save'))),
            ),
          ],
        ),
      ),
    );
  }
}
