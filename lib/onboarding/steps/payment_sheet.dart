import '../../utils/legacy_icons.dart';
import '../../widgets/safe_sheet.dart';
import 'package:flutter/material.dart';

import '../../models/payment_account.dart';
import '../../services/payment_account_store.dart';
import '../../utils/account_style.dart';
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
  bool allowNegative = false,
}) {
  return showSafeSheet<PaymentDraft>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _PaymentSheet(
      initial: initial,
      validator: validator,
      lockName: lockName,
      lockBalance: lockBalance,
      allowNegative: allowNegative,
    ),
  );
}

class _PaymentSheet extends StatefulWidget {
  const _PaymentSheet({
    required this.initial,
    required this.validator,
    required this.lockName,
    required this.lockBalance,
    required this.allowNegative,
  });
  final PaymentDraft? initial;
  final PaymentValidator validator;
  final bool lockName;
  final bool lockBalance;

  /// Only an old account taken over from its transactions may open with a
  /// negative balance (what it already had); a new account starts at 0+.
  final bool allowNegative;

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
  late int? _iconCode = widget.initial?.iconCode == null
      ? null
      : LegacyIcons.upgrade(widget.initial!.iconCode!);
  late int? _colorValue = widget.initial?.colorValue;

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
      if (quickWalletNames.contains(bank)) {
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
        balanceSatang: Money.parse(_balance.text, allowNegative: true)!,
        createdFromSlip: widget.initial?.createdFromSlip ?? false,
        iconCode: _iconCode,
        colorValue: _colorValue,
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
    final satang = Money.parse(_balance.text, allowNegative: true) ?? 0;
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
              colorOverride: _colorValue == null ? null : Color(_colorValue!),
              iconOverride: accountIconFromCode(_iconCode),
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
              BankShortcutGroups(
                selected: _bank.text.trim(),
                onPick: _pickBank,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _bank,
                maxLength: 30,
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() {}),
                decoration: obDecoration(T.get('obBankName'),
                    hint: T.get('obBankNameHint')),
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
                  hint: T.get('obAccountNameHint'),
                  error: nameError,
                  helper: widget.lockName ? T.get('obNameLocked') : null),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _balance,
              enabled: !widget.lockBalance,
              keyboardType: TextInputType.numberWithOptions(
                  decimal: true, signed: widget.allowNegative),
              textInputAction: TextInputAction.done,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submit(),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              decoration: obDecoration(T.get('obBalanceLabel'),
                      hint: T.get('obBalanceHint'),
                      error: balanceError,
                      helper: T.get('obBalanceHelp'))
                  .copyWith(prefixText: '${Money.symbol} '),
            ),
            const SizedBox(height: 8),
            ScrambleText(T.get('pickColor'),
                style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final c in accountColorChoices)
                Semantics(
                  button: true,
                  selected: _colorValue == c.toARGB32(),
                  child: GestureDetector(
                    onTap: () => setState(() => _colorValue =
                        _colorValue == c.toARGB32() ? null : c.toARGB32()),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: _colorValue == c.toARGB32()
                            ? Border.all(
                                color: Theme.of(context).colorScheme.onSurface,
                                width: 3)
                            : null,
                      ),
                      child: _colorValue == c.toARGB32()
                          ? const Icon(Icons.check_rounded,
                              color: Colors.white, size: 18)
                          : null,
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 14),
            ScrambleText(T.get('selectIcon'),
                style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final icon in accountIconChoices)
                Semantics(
                  button: true,
                  selected: _iconCode == icon.codePoint,
                  child: GestureDetector(
                    onTap: () => setState(() => _iconCode =
                        _iconCode == icon.codePoint ? null : icon.codePoint),
                    child: Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: _iconCode == icon.codePoint
                            ? Theme.of(context).colorScheme.secondaryContainer
                            : Colors.transparent,
                        border: Border.all(
                            color: _iconCode == icon.codePoint
                                ? Theme.of(context).colorScheme.secondary
                                : Theme.of(context).colorScheme.outlineVariant),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(icon,
                          color: _iconCode == icon.codePoint
                              ? Theme.of(context).colorScheme.secondary
                              : Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ),
                ),
            ]),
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
