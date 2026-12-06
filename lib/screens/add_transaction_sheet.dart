
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../main.dart' show languageNotifier;
import '../utils/l10n.dart';
import '../utils/money.dart';
import '../widgets/scramble_text.dart';
import '../widgets/skeleton_loader.dart';

enum TxKind { expense, income, transfer }

/// A category or payment account the sheet can offer.
class SheetOption {
  const SheetOption(this.name, this.icon, this.color);
  final String name;
  final IconData icon;
  final Color color;
}

class SlipReadRequest {
  const SlipReadRequest({
    required this.current,
    required this.initial,
    required this.dateEdited,
    required this.timeEdited,
  });
  final DateTime current;
  final DateTime initial;
  final bool dateEdited;
  final bool timeEdited;
}

/// What reading a slip filled in. Null fields leave the form untouched.
class SlipPrefill {
  const SlipPrefill({
    this.title,
    this.amount,
    this.date,
    this.reference,
    this.imageBytes,
    this.message,
    this.isError = false,
  });
  final String? title;
  final double? amount;
  final DateTime? date;
  final String? reference;
  final Uint8List? imageBytes;
  final String? message;
  final bool isError;
}

class NewTransaction {
  const NewTransaction({
    required this.kind,
    required this.title,
    required this.amount,
    required this.date,
    required this.reference,
    this.category,
    this.payment,
    this.toPayment,
  });
  final TxKind kind;
  final String title;
  final double amount;
  final DateTime date;
  final String reference;
  final String? category;
  final String? payment;
  final String? toPayment;
}

Future<void> showAddTransactionSheet(
  BuildContext context, {
  required List<SheetOption> categories,
  required List<SheetOption> payments,
  required Future<void> Function(NewTransaction tx) onSave,
  Future<SlipPrefill?> Function(SlipReadRequest request)? readSlip,
  TxKind initialKind = TxKind.expense,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (_) => _AddTransactionSheet(
      categories: categories,
      payments: payments,
      onSave: onSave,
      readSlip: readSlip,
      initialKind: initialKind,
    ),
  );
}

Color kindColor(TxKind k) => switch (k) {
      TxKind.expense => const Color(0xFFE53935),
      TxKind.income => const Color(0xFF2E9E5B),
      TxKind.transfer => const Color(0xFF3D6FD8),
    };

class _AddTransactionSheet extends StatefulWidget {
  const _AddTransactionSheet({
    required this.categories,
    required this.payments,
    required this.onSave,
    required this.readSlip,
    required this.initialKind,
  });
  final List<SheetOption> categories;
  final List<SheetOption> payments;
  final Future<void> Function(NewTransaction) onSave;
  final Future<SlipPrefill?> Function(SlipReadRequest)? readSlip;
  final TxKind initialKind;

  @override
  State<_AddTransactionSheet> createState() => _AddTransactionSheetState();
}

class _AddTransactionSheetState extends State<_AddTransactionSheet> {
  late TxKind _kind = widget.initialKind;
  final _amount = TextEditingController();
  final _title = TextEditingController();
  final _reference = TextEditingController();
  late final DateTime _initial = DateTime.now();
  late DateTime _date = _initial;
  bool _dateEdited = false;
  bool _timeEdited = false;
  late String? _category =
      widget.categories.isEmpty ? null : widget.categories.first.name;
  late String? _payment =
      widget.payments.isEmpty ? null : widget.payments.first.name;
  late String? _toPayment = widget.payments.length > 1
      ? widget.payments[1].name
      : (widget.payments.isEmpty ? null : widget.payments.first.name);
  Uint8List? _slipImage;
  String? _slipMessage;
  bool _slipError = false;
  bool _reading = false;
  bool _saving = false;
  String? _amountError;
  String? _titleError;
  String? _accountError;
  String? _suggestedTitle;
  String? _suggestedReference;

  @override
  void dispose() {
    _amount.dispose();
    _title.dispose();
    _reference.dispose();
    super.dispose();
  }

  Color get _color => kindColor(_kind);

  Future<void> _scan() async {
    final read = widget.readSlip;
    if (read == null) return;
    setState(() {
      _reading = true;
      _slipError = false;
      _slipMessage = T.get('slipOcrProcessing');
    });
    try {
      final r = await read(SlipReadRequest(
        current: _date,
        initial: _initial,
        dateEdited: _dateEdited,
        timeEdited: _timeEdited,
      ));
      if (!mounted) return;
      if (r == null) {
        setState(() {
          _reading = false;
          _slipMessage = null;
        });
        return;
      }
      if (r.title != null &&
          (_title.text.trim().isEmpty || _title.text == _suggestedTitle)) {
        _suggestedTitle = r.title;
        _title.text = r.title!;
      }
      if (r.reference != null &&
          (_reference.text.trim().isEmpty ||
              _reference.text == _suggestedReference)) {
        _suggestedReference = r.reference;
        _reference.text = r.reference!;
      }
      if (r.amount != null) _amount.text = r.amount!.toStringAsFixed(2);
      setState(() {
        _slipImage = r.imageBytes ?? _slipImage;
        _date = r.date ?? _date;
        _slipMessage = r.message;
        _slipError = r.isError;
        _reading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _reading = false;
        _slipError = true;
        _slipMessage = T.get('slipOcrFailed');
      });
    }
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(1900),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (d == null || !mounted) return;
    _dateEdited = true;
    setState(() => _date = DateTime(
        d.year, d.month, d.day, _date.hour, _date.minute, _date.second));
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(_date));
    if (t == null || !mounted) return;
    _timeEdited = true;
    setState(() =>
        _date = DateTime(_date.year, _date.month, _date.day, t.hour, t.minute));
  }

  Future<void> _save() async {
    if (_saving || _reading) return;
    final satang = Money.parse(_amount.text.replaceAll(',', ''));
    final amount = satang == null ? null : Money.toBaht(satang);
    String? amountError;
    String? titleError;
    String? accountError;
    if (amount == null || amount <= 0) amountError = T.get('obBalanceInvalid');
    if (_kind != TxKind.transfer && _title.text.trim().isEmpty) {
      titleError = T.get('titleRequired');
    }
    if (_kind == TxKind.transfer &&
        (_payment == null || _payment == _toPayment)) {
      accountError = T.get('transferSameAccount');
    }
    setState(() {
      _amountError = amountError;
      _titleError = titleError;
      _accountError = accountError;
    });
    if (amountError != null || titleError != null || accountError != null) {
      HapticFeedback.lightImpact();
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.onSave(NewTransaction(
        kind: _kind,
        title: _title.text.trim(),
        amount: amount!,
        date: _date,
        reference: _reference.text.trim(),
        category: _kind == TxKind.transfer ? null : _category,
        payment: _payment,
        toPayment: _toPayment,
      ));
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(T.get('saveError'))));
    }
  }

  // ---- pieces --------------------------------------------------------

  Widget _kindTabs() {
    final scheme = Theme.of(context).colorScheme;
    Widget tab(TxKind k, IconData icon, String key) {
      final selected = _kind == k;
      final c = kindColor(k);
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          child: GestureDetector(
            onTap: _saving ? null : () => setState(() => _kind = k),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              padding: const EdgeInsets.symmetric(vertical: 11),
              decoration: BoxDecoration(
                color: selected ? c : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon,
                      size: 18,
                      color: selected ? Colors.white : scheme.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Flexible(
                    child: ScrambleText(T.get(key),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color:
                              selected ? Colors.white : scheme.onSurfaceVariant,
                        )),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: .6),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(children: [
        tab(TxKind.expense, Icons.arrow_upward_rounded, 'expense'),
        tab(TxKind.income, Icons.arrow_downward_rounded, 'income'),
        tab(TxKind.transfer, Icons.swap_horiz_rounded, 'transfer'),
      ]),
    );
  }

  Widget _amountHero() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          colors: [
            _color.withValues(alpha: .16),
            _color.withValues(alpha: .05)
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: _color.withValues(alpha: .35)),
      ),
      child: Column(
        children: [
          ScrambleText(T.get('amountLabel'),
              style: TextStyle(
                  color: _color, fontWeight: FontWeight.w700, fontSize: 13)),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(Money.symbol,
                  style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      color: _color)),
              const SizedBox(width: 6),
              IntrinsicWidth(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 90),
                  child: TextField(
                    controller: _amount,
                    enabled: !_reading && !_saving,
                    textAlign: TextAlign.center,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    style: TextStyle(
                        fontSize: 40,
                        fontWeight: FontWeight.w800,
                        color: _color),
                    decoration: const InputDecoration(
                      hintText: '0.00',
                      border: InputBorder.none,
                      isDense: true,
                    ),
                    onChanged: (_) => setState(() => _amountError = null),
                  ),
                ),
              ),
            ],
          ),
          if (_amountError != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(_amountError!,
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontSize: 12)),
            ),
        ],
      ),
    );
  }

  Widget _slipBlock() {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: _reading || _saving ? null : _scan,
          icon: _reading
              ? const SkeletonPulse(
                  child: SkeletonBlock(width: 18, height: 18, radius: 9))
              : const Icon(Icons.document_scanner_outlined),
          label: ScrambleText(T.get('scanSlip')),
          style: OutlinedButton.styleFrom(
            foregroundColor: _color,
            side: BorderSide(color: _color.withValues(alpha: .5)),
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        if (_slipMessage != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(_slipMessage!,
                style: TextStyle(
                    fontSize: 12,
                    color: _slipError ? scheme.error : scheme.primary)),
          ),
        if (_slipImage != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.memory(_slipImage!,
                  cacheWidth: 600,
                  height: 110,
                  width: double.infinity,
                  fit: BoxFit.contain),
            ),
          ),
      ],
    );
  }

  Widget _label(String key) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: ScrambleText(T.get(key),
            style: Theme.of(context)
                .textTheme
                .labelLarge
                ?.copyWith(fontWeight: FontWeight.w700)),
      );

  Widget _chip(SheetOption o, bool selected, VoidCallback onTap) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: o.name,
      child: GestureDetector(
        onTap: _saving ? null : onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.fromLTRB(8, 7, 14, 7),
          decoration: BoxDecoration(
            color: selected
                ? o.color.withValues(alpha: .16)
                : scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: selected ? o.color : scheme.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: o.color.withValues(alpha: selected ? .95 : .2),
                child: Icon(o.icon,
                    size: 15, color: selected ? Colors.white : o.color),
              ),
              const SizedBox(width: 8),
              Text(o.name,
                  style: TextStyle(
                      fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w500)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _categoryPicker() => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final c in widget.categories)
            _chip(c, c.name == _category,
                () => setState(() => _category = c.name)),
        ],
      );

  Widget _paymentPicker() => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final p in widget.payments)
            _chip(
                p, p.name == _payment, () => setState(() => _payment = p.name)),
        ],
      );

  Widget _transferPickers() {
    final scheme = Theme.of(context).colorScheme;
    Widget column(String key, String? value, ValueChanged<String> onPick) =>
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ScrambleText(T.get(key),
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurfaceVariant)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final p in widget.payments)
                  _chip(p, p.name == value, () => onPick(p.name)),
              ]),
            ],
          ),
        );

    return Column(
      children: [
        column(
            'fromAccount',
            _payment,
            (v) => setState(() {
                  _payment = v;
                  _accountError = null;
                })),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: IconButton.filledTonal(
            tooltip: T.get('transfer'),
            icon: const Icon(Icons.swap_vert_rounded),
            onPressed: () => setState(() {
              final t = _payment;
              _payment = _toPayment;
              _toPayment = t;
            }),
          ),
        ),
        column(
            'toAccount',
            _toPayment,
            (v) => setState(() {
                  _toPayment = v;
                  _accountError = null;
                })),
        if (_accountError != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(_accountError!,
                style: TextStyle(color: scheme.error, fontSize: 12)),
          ),
      ],
    );
  }

  Widget _pill(IconData icon, String text, VoidCallback onTap) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _saving || _reading ? null : onTap,
        child: Ink(
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Row(children: [
            Icon(icon, size: 18, color: _color),
            const SizedBox(width: 8),
            Expanded(
                child: Text(text,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600))),
          ]),
        ),
      ),
    );
  }

  InputDecoration _field(String label, IconData icon, {String? error}) =>
      InputDecoration(
        labelText: label,
        errorText: error,
        prefixIcon: Icon(icon, color: _color),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerLow,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: _color, width: 2)),
      );

  @override
  Widget build(BuildContext context) {
    final locale = languageNotifier.value == 'th' ? 'th' : 'en';
    final inset = MediaQuery.of(context).viewInsets.bottom;
    final transfer = _kind == TxKind.transfer;
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 0, 18, 16 + inset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _kindTabs(),
                  const SizedBox(height: 14),
                  _amountHero(),
                  if (widget.readSlip != null) ...[
                    const SizedBox(height: 12),
                    _slipBlock(),
                  ],
                  const SizedBox(height: 14),
                  TextField(
                    controller: _title,
                    enabled: !_saving,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => setState(() => _titleError = null),
                    decoration: _field(
                      T.get(transfer ? 'optionalNote' : 'titleLabel'),
                      transfer ? Icons.notes : Icons.edit_outlined,
                      error: _titleError,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(children: [
                    _pill(Icons.calendar_today_outlined,
                        DateFormat.yMMMd(locale).format(_date), _pickDate),
                    const SizedBox(width: 10),
                    _pill(Icons.schedule, DateFormat.Hm(locale).format(_date),
                        _pickTime),
                  ]),
                  if (!transfer) ...[
                    _label('categoryLabel'),
                    _categoryPicker(),
                    _label('paymentLabel'),
                    _paymentPicker(),
                  ] else ...[
                    _label('transferBetweenAccounts'),
                    _transferPickers(),
                  ],
                  const SizedBox(height: 16),
                  TextField(
                    controller: _reference,
                    enabled: !_reading && !_saving,
                    textCapitalization: TextCapitalization.characters,
                    decoration:
                        _field(T.get('transactionReference'), Icons.tag),
                  ),
                  const SizedBox(height: 18),
                ],
              ),
            ),
          ),
          SizedBox(
            width: double.infinity,
            height: 54,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _color,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
              onPressed: _saving || _reading ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                          strokeWidth: 2.5, color: Colors.white))
                  : ScrambleText(T.get(transfer ? 'confirmTransfer' : 'save'),
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }
}
