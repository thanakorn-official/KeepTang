import '../widgets/safe_sheet.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../main.dart' show languageNotifier;
import '../services/quick_add_parser.dart';
import '../services/receipt_items_parser.dart';
import '../services/smart_memory_service.dart';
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
    this.rawText,
  });
  final String? rawText;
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
  SmartMemory? memory,
  Set<String> existingReferences = const {},
}) {
  return showSafeSheet<void>(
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
      memory: memory ?? SmartMemory(),
      existingReferences: existingReferences,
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
    required this.memory,
    required this.existingReferences,
  });
  final SmartMemory memory;
  final Set<String> existingReferences;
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

  // ---- smart add ----------------------------------------------------
  final _quick = TextEditingController();
  QuickAddResult? _quickResult;
  _Src _titleSrc = _Src.none;
  _Src _amountSrc = _Src.none;
  _Src _categorySrc = _Src.none;
  _Src _paymentSrc = _Src.none;
  List<MemoryEntry> _titleSuggestions = const [];
  MemoryEntry? _matched;
  List<ReceiptItem> _receiptItems = const [];
  bool _slipDuplicate = false;
  late final List<_Shortcut> _shortcuts = _buildShortcuts();

  List<_Shortcut> _buildShortcuts() {
    final m = widget.memory;
    final now = DateTime.now();
    final seen = <String>{};
    final out = <_Shortcut>[];
    void add(MemoryEntry e, IconData icon) {
      if (out.length >= 10 || !seen.add(e.key)) return;
      out.add(_Shortcut(e, icon));
    }

    for (final e in m.favorites()) {
      add(e, Icons.star_rounded);
    }
    for (final r in m.recurring(now)) {
      add(r.entry, Icons.event_repeat_rounded);
    }
    for (final e in m.forNow(now)) {
      add(e, Icons.schedule_rounded);
    }
    for (final e in m.frequent()) {
      add(e, Icons.local_fire_department_rounded);
    }
    for (final e in m.recentlyUsed()) {
      add(e, Icons.history_rounded);
    }
    return out;
  }

  bool _hasCategory(String? name) =>
      name != null && widget.categories.any((c) => c.name == name);
  bool _hasPayment(String? name) =>
      name != null && widget.payments.any((p) => p.name == name);

  /// Copies a remembered item into the form (title, last price, category,
  /// payment). Nothing is saved: the user can still change every field.
  void _applyEntry(MemoryEntry e) {
    setState(() {
      if (_kind != TxKind.transfer) {
        _kind = e.isExpense ? TxKind.expense : TxKind.income;
      }
      _title.text = e.title;
      _titleSrc = _Src.history;
      _amount.text = (e.lastAmountSatang / 100).toStringAsFixed(2);
      _amountSrc = _Src.history;
      if (_hasCategory(e.category)) {
        _category = e.category;
        _categorySrc = _Src.history;
      }
      if (_hasPayment(e.payment)) {
        _payment = e.payment;
        _paymentSrc = _Src.history;
      }
      _titleError = null;
      _amountError = null;
      _refreshTitleHints();
    });
  }

  void _refreshTitleHints() {
    final text = _title.text.trim();
    _matched = text.isEmpty ? null : widget.memory.find(text);
    _titleSuggestions = text.isEmpty
        ? const []
        : [
            for (final e in widget.memory.suggest(text))
              if (e.key != SmartMemory.normalize(text)) e,
          ];
  }

  void _onQuickChanged(String text) {
    setState(() {
      _quickResult = text.trim().isEmpty
          ? null
          : QuickAddParser.parse(
              text,
              memory: widget.memory,
              categories: [for (final c in widget.categories) c.name],
            );
    });
  }

  void _applyQuick() {
    final r = _quickResult;
    if (r == null || !r.isUsable) return;
    HapticFeedback.selectionClick();
    setState(() {
      if (_kind != TxKind.transfer && r.isExpense != null) {
        _kind = r.isExpense! ? TxKind.expense : TxKind.income;
      }
      _title.text = r.title;
      _titleSrc = _Src.quick;
      _amount.text = r.amount!.toStringAsFixed(2);
      _amountSrc = _Src.quick;
      if (r.date != null) {
        _date = r.date!;
        _dateEdited = true;
        if (r.hasTime) _timeEdited = true;
      }
      if (_hasCategory(r.category)) {
        _category = r.category;
        _categorySrc = r.categoryFromMemory ? _Src.history : _Src.quick;
      }
      if (_hasPayment(r.payment)) {
        _payment = r.payment;
        _paymentSrc = _Src.history;
      }
      _quick.clear();
      _quickResult = null;
      _titleError = null;
      _amountError = null;
      _refreshTitleHints();
    });
    FocusScope.of(context).unfocus();
  }

  String _normalizeRef(String r) => r.trim().toUpperCase();

  @override
  void dispose() {
    _amount.dispose();
    _title.dispose();
    _reference.dispose();
    _quick.dispose();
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
        _titleSrc = _Src.slip;
      }
      if (r.reference != null &&
          (_reference.text.trim().isEmpty ||
              _reference.text == _suggestedReference)) {
        _suggestedReference = r.reference;
        _reference.text = r.reference!;
      }
      if (r.amount != null) {
        _amount.text = r.amount!.toStringAsFixed(2);
        _amountSrc = _Src.slip;
      }
      // A slip names the payee: let the user's own history say how they
      // usually file that payee.
      final known = _title.text.trim().isEmpty
          ? null
          : (widget.memory.find(_title.text) ??
              widget.memory.suggest(_title.text, limit: 1).firstOrNull);
      if (known != null) {
        if (_hasCategory(known.category) && _categorySrc == _Src.none) {
          _category = known.category;
          _categorySrc = _Src.history;
        }
        if (_hasPayment(known.payment) && _paymentSrc == _Src.none) {
          _payment = known.payment;
          _paymentSrc = _Src.history;
        }
      }
      final ref = _normalizeRef(_reference.text);
      final items = r.rawText == null
          ? const <ReceiptItem>[]
          : ReceiptItemsParser.parse(r.rawText!);
      _refreshTitleHints();
      setState(() {
        _receiptItems = items.length >= 2 ? items : const [];
        _slipDuplicate =
            ref.isNotEmpty && widget.existingReferences.contains(ref);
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

  /// Remembers what was just saved. Best effort: a memory failure must
  /// never turn a successful save into an error.
  Future<void> _learn(double amount) async {
    if (_kind == TxKind.transfer) return;
    try {
      widget.memory.learn(
        title: _title.text,
        amountSatang: (amount * 100).round(),
        isExpense: _kind == TxKind.expense,
        at: _date,
        category: _category,
        payment: _payment,
        fromSlip: _slipImage != null || _titleSrc == _Src.slip,
      );
      await SmartMemoryStore.save(widget.memory);
    } catch (_) {}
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
    final ref = _normalizeRef(_reference.text);
    if (_kind != TxKind.transfer &&
        ref.isNotEmpty &&
        widget.existingReferences.contains(ref)) {
      final again = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.copy_all_rounded),
          title: Text(T.get('duplicateSaveTitle')),
          content: Text(T.get('duplicateSaveBody')),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(T.get('cancel'))),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(T.get('saveAnyway'))),
          ],
        ),
      );
      if (again != true || !mounted) return;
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
      unawaited(_learn(amount));
      HapticFeedback.lightImpact();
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
          // The amount is a display number: it keeps a readable size but
          // does not grow without limit with the system text size.
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.15,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(Money.symbol,
                    style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w800,
                        color: _color)),
                const SizedBox(width: 6),
                Flexible(
                  child: IntrinsicWidth(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 90),
                      child: TextField(
                        controller: _amount,
                        enabled: !_reading && !_saving,
                        textAlign: TextAlign.center,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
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
                        onChanged: (_) => setState(() {
                          _amountError = null;
                          _amountSrc = _Src.none;
                        }),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          _srcBadge(_amountSrc),
          _priceHints(),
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

  // ---- smart add pieces ----------------------------------------------

  /// Says where a filled-in value came from, so a suggestion is never
  /// mistaken for something the user typed or the slip printed.
  Widget _srcBadge(_Src src, {bool pad = true}) {
    if (src == _Src.none) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final (icon, key, color) = switch (src) {
      _Src.history => (
          Icons.auto_awesome_rounded,
          'srcHistory',
          scheme.tertiary
        ),
      _Src.slip => (Icons.document_scanner_rounded, 'srcSlip', scheme.primary),
      _Src.quick => (Icons.bolt_rounded, 'srcQuick', scheme.secondary),
      _Src.none => (Icons.circle, '', scheme.primary),
    };
    return Padding(
      padding: EdgeInsets.only(top: pad ? 6 : 0, bottom: pad ? 0 : 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment:
            pad ? MainAxisAlignment.center : MainAxisAlignment.start,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(T.get(key),
              style: TextStyle(
                  fontSize: 11, fontWeight: FontWeight.w600, color: color)),
        ],
      ),
    );
  }

  Widget _quickAddBar() {
    final scheme = Theme.of(context).colorScheme;
    final r = _quickResult;
    final locale = languageNotifier.value == 'th' ? 'th' : 'en';
    Widget chip(IconData icon, String text) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: _color.withValues(alpha: .1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 14, color: _color),
            const SizedBox(width: 4),
            Flexible(
              child: Text(text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _color)),
            ),
          ]),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _quick,
          enabled: !_saving && !_reading,
          textInputAction: TextInputAction.done,
          onChanged: _onQuickChanged,
          onSubmitted: (_) => _applyQuick(),
          decoration: InputDecoration(
            hintText: T.get('quickAddHint'),
            hintStyle: const TextStyle(fontSize: 13),
            prefixIcon: Icon(Icons.bolt_rounded, color: _color),
            isDense: true,
            filled: true,
            fillColor: scheme.surfaceContainerHighest.withValues(alpha: .5),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none),
            suffixIcon: r != null && r.isUsable
                ? IconButton(
                    tooltip: T.get('quickAddUse'),
                    onPressed: _applyQuick,
                    icon: Icon(Icons.check_circle_rounded, color: _color),
                  )
                : null,
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: r == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: r.isUsable
                      ? Wrap(spacing: 6, runSpacing: 6, children: [
                          chip(Icons.edit_outlined, r.title),
                          chip(Icons.payments_outlined,
                              '${Money.symbol}${r.amount!.toStringAsFixed(2)}'),
                          if (r.date != null)
                            chip(
                                Icons.calendar_today_outlined,
                                r.hasTime
                                    ? DateFormat.yMMMd(locale)
                                        .add_Hm()
                                        .format(r.date!)
                                    : DateFormat.yMMMd(locale).format(r.date!)),
                          if (r.category != null)
                            chip(
                                r.categoryFromMemory
                                    ? Icons.auto_awesome_rounded
                                    : Icons.label_outline,
                                r.category!),
                        ])
                      : Text(T.get('quickAddNotUnderstood'),
                          style: TextStyle(
                              fontSize: 12, color: scheme.onSurfaceVariant)),
                ),
        ),
      ],
    );
  }

  /// Favourites, regulars that are due, habits for this time, frequent and
  /// recent items from the user's own history: one tap fills the form.
  Widget _shortcutRow() {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(T.get('smartShortcuts'),
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurfaceVariant)),
          const SizedBox(height: 6),
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _shortcuts.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final sc = _shortcuts[i];
                return Semantics(
                  button: true,
                  label: sc.entry.title,
                  child: GestureDetector(
                    onTap: _saving ? null : () => _applyEntry(sc.entry),
                    onLongPress: () {
                      setState(() {
                        widget.memory.toggleFavorite(sc.entry.key);
                      });
                      SmartMemoryStore.save(widget.memory);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: scheme.outlineVariant),
                      ),
                      child: Row(children: [
                        Icon(sc.icon,
                            size: 16,
                            color: sc.entry.favorite
                                ? Colors.amber.shade700
                                : _color),
                        const SizedBox(width: 6),
                        Text(sc.entry.title,
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w700)),
                        const SizedBox(width: 6),
                        Text(
                            '${Money.symbol}${(sc.entry.lastAmountSatang / 100).toStringAsFixed(0)}',
                            style: TextStyle(
                                fontSize: 12, color: scheme.onSurfaceVariant)),
                      ]),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// Matching remembered items while the title is typed.
  Widget _titleSuggestionList() {
    if (_titleSuggestions.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(top: 6),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(children: [
        for (final e in _titleSuggestions)
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: _saving ? null : () => _applyEntry(e),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(children: [
                Icon(Icons.auto_awesome_rounded,
                    size: 15, color: scheme.tertiary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(e.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
                if (e.category != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(e.category!,
                        style: TextStyle(
                            fontSize: 11, color: scheme.onSurfaceVariant)),
                  ),
                Text(
                    '${Money.symbol}${(e.lastAmountSatang / 100).toStringAsFixed(0)}',
                    style: const TextStyle(fontWeight: FontWeight.w800)),
              ]),
            ),
          ),
      ]),
    );
  }

  /// Last and most frequent price of the matched item, plus a warning when
  /// the typed amount is far from what it usually costs.
  Widget _priceHints() {
    final e = _matched;
    if (e == null || _kind == TxKind.transfer) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final last = e.lastAmountSatang;
    final frequent = e.frequentPriceSatang;
    final typedSatang = Money.parse(_amount.text.replaceAll(',', ''));
    final check =
        typedSatang == null ? null : widget.memory.checkPrice(e, typedSatang);

    Widget price(String labelKey, int satang) => ActionChip(
          visualDensity: VisualDensity.compact,
          label: Text(
              '${T.get(labelKey)} ${Money.symbol}${(satang / 100).toStringAsFixed(satang % 100 == 0 ? 0 : 2)}',
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w700, color: _color)),
          side: BorderSide(color: _color.withValues(alpha: .35)),
          backgroundColor: _color.withValues(alpha: .07),
          onPressed: () => setState(() {
            _amount.text = (satang / 100).toStringAsFixed(2);
            _amountSrc = _Src.history;
            _amountError = null;
          }),
        );

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(children: [
        Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
          if (last > 0) price('priceLast', last),
          if (frequent != null && frequent != last)
            price('priceFrequent', frequent),
        ]),
        if (check != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.warning_amber_rounded, size: 16, color: scheme.error),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  T
                      .get(check.verdict == PriceVerdict.high
                          ? 'priceHigh'
                          : 'priceLow')
                      .replaceAll('{amount}',
                          '${Money.symbol}${(check.typicalSatang / 100).toStringAsFixed(0)}'),
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: scheme.error),
                ),
              ),
            ]),
          ),
      ]),
    );
  }

  /// Product lines read from a receipt photo (read-only; shown so the user
  /// can check the total and borrow a name).
  Widget _receiptCard() {
    final scheme = Theme.of(context).colorScheme;
    final sum = _receiptItems.fold<double>(0, (a, i) => a + i.total);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.receipt_long_rounded, size: 16, color: _color),
            const SizedBox(width: 6),
            Expanded(
              child: Text(T.get('receiptItems'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 13)),
            ),
            TextButton(
              onPressed: () => setState(() {
                final first = _receiptItems.first.name;
                _title.text = _receiptItems.length > 1
                    ? '$first +${_receiptItems.length - 1}'
                    : first;
                _titleSrc = _Src.slip;
                _refreshTitleHints();
              }),
              child: Text(T.get('receiptUseName')),
            ),
          ]),
          for (final i in _receiptItems)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(children: [
                SizedBox(
                  width: 30,
                  child: Text('${i.quantity}×',
                      style: TextStyle(
                          fontSize: 12, color: scheme.onSurfaceVariant)),
                ),
                Expanded(
                  child: Text(i.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13)),
                ),
                Text('${Money.symbol}${i.total.toStringAsFixed(2)}',
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700)),
              ]),
            ),
          const Divider(height: 14),
          Row(children: [
            Expanded(
              child: Text(T.get('receiptSum'),
                  style:
                      TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
            ),
            Text('${Money.symbol}${sum.toStringAsFixed(2)}',
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          ]),
        ],
      ),
    );
  }

  Widget _categoryPicker() => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final c in widget.categories)
            _chip(
                c,
                c.name == _category,
                () => setState(() {
                      _category = c.name;
                      _categorySrc = _Src.none;
                    })),
        ],
      );

  Widget _paymentPicker() => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final p in widget.payments)
            _chip(
                p,
                p.name == _payment,
                () => setState(() {
                      _payment = p.name;
                      _paymentSrc = _Src.none;
                    })),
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
                  if (!transfer) ...[
                    const SizedBox(height: 12),
                    _quickAddBar(),
                    if (_shortcuts.isNotEmpty &&
                        _title.text.isEmpty &&
                        _amount.text.isEmpty)
                      _shortcutRow(),
                  ],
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
                    onChanged: (_) => setState(() {
                      _titleError = null;
                      _titleSrc = _Src.none;
                      _refreshTitleHints();
                    }),
                    decoration: _field(
                      T.get(transfer ? 'optionalNote' : 'titleLabel'),
                      transfer ? Icons.notes : Icons.edit_outlined,
                      error: _titleError,
                    ),
                  ),
                  _srcBadge(_titleSrc),
                  if (!transfer) _titleSuggestionList(),
                  if (_receiptItems.isNotEmpty) _receiptCard(),
                  const SizedBox(height: 12),
                  Row(children: [
                    _pill(Icons.calendar_today_outlined,
                        DateFormat.yMMMd(locale).format(_date), _pickDate),
                    const SizedBox(width: 10),
                    _pill(Icons.schedule, DateFormat.Hm(locale).format(_date),
                        _pickTime),
                  ]),
                  if (_slipDuplicate)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Row(children: [
                        Icon(Icons.warning_amber_rounded,
                            size: 18,
                            color: Theme.of(context).colorScheme.error),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(T.get('slipDuplicate'),
                              style: TextStyle(
                                  fontSize: 12,
                                  color: Theme.of(context).colorScheme.error)),
                        ),
                      ]),
                    ),
                  if (!transfer) ...[
                    _label('categoryLabel'),
                    _srcBadge(_categorySrc, pad: false),
                    _categoryPicker(),
                    _label('paymentLabel'),
                    _srcBadge(_paymentSrc, pad: false),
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

/// Where a pre-filled value came from.
enum _Src { none, history, slip, quick }

class _Shortcut {
  const _Shortcut(this.entry, this.icon);
  final MemoryEntry entry;
  final IconData icon;
}
