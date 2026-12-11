import '../widgets/pattern_background.dart';
import 'package:flutter/material.dart';
import '../widgets/state_message.dart';
import '../widgets/content_width.dart';

import '../models/transaction_model.dart';
import '../services/guest_service.dart';
import '../services/smart_memory_service.dart';
import '../utils/category_style.dart';
import '../utils/l10n.dart';
import '../utils/money.dart';
import '../widgets/safe_sheet.dart';
import '../widgets/scramble_text.dart';

/// The items the user saves again and again (at least [kFrequentUses] times,
/// or starred), with their usual category, account and price. They can be
/// corrected, starred, deleted (with undo) or reset. Nothing here touches
/// transactions.
const kFrequentUses = 5;

class SmartMemoryScreen extends StatefulWidget {
  const SmartMemoryScreen({super.key});

  @override
  State<SmartMemoryScreen> createState() => _SmartMemoryScreenState();
}

class _SmartMemoryScreenState extends State<SmartMemoryScreen> {
  SmartMemory? _memory;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final m = await SmartMemoryStore.load();
      if (mounted) setState(() => _memory = m);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _persist() async {
    try {
      await SmartMemoryStore.save(_memory!);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(T.get('smartMemoryError'))));
    }
    if (mounted) setState(() {});
  }

  Future<void> _reset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(T.get('smartMemoryReset')),
        content: Text(T.get('smartMemoryResetConfirm')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(T.get('cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(T.get('delete'))),
        ],
      ),
    );
    if (ok != true) return;
    _memory!.clear();
    // Cleared on purpose: do not silently relearn the old history.
    _memory!.bootstrapped = true;
    await _persist();
  }

  Future<void> _rebuild() async {
    try {
      final snap = await GuestService.activeDocument
          .collection('transactions')
          .get()
          .timeout(const Duration(seconds: 20));
      final txs = <TransactionModel>[];
      for (final d in snap.docs) {
        try {
          txs.add(TransactionModel.fromMap({...d.data(), 'id': d.id}));
        } catch (_) {
          // A malformed document is skipped, not fatal.
        }
      }
      final memory = SmartMemory()..learnFromHistory(txs);
      _memory = memory;
      await _persist();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(T.count('smartMemoryRebuilt', memory.length))));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(T.get('smartMemoryError'))));
    }
  }

  Future<void> _edit(MemoryEntry e) async {
    final title = TextEditingController(text: e.title);
    final category = TextEditingController(text: e.category ?? '');
    final payment = TextEditingController(text: e.payment ?? '');
    final ok = await showSafeSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
            20, 0, 20, 16 + MediaQuery.viewInsetsOf(ctx).bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(T.get('smartMemoryEdit'),
                  style: Theme.of(ctx)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 16),
              TextField(
                  controller: title,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                      labelText: T.get('titleLabel'),
                      prefixIcon: const Icon(Icons.edit_rounded))),
              const SizedBox(height: 12),
              TextField(
                  controller: category,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                      labelText: T.get('categoryLabel'),
                      prefixIcon: const Icon(Icons.category_rounded))),
              const SizedBox(height: 12),
              TextField(
                  controller: payment,
                  decoration: InputDecoration(
                      labelText: T.get('paymentLabel'),
                      prefixIcon:
                          const Icon(Icons.account_balance_wallet_rounded))),
              const SizedBox(height: 20),
              Row(children: [
                Expanded(
                  child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: Text(T.get('cancel'))),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(T.get('save'))),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
    final newTitle = title.text.trim(), newCat = category.text.trim();
    final newPay = payment.text.trim();
    title.dispose();
    category.dispose();
    payment.dispose();
    if (ok != true || newTitle.isEmpty) return;
    _memory!.edit(e.key, title: newTitle, category: newCat, payment: newPay);
    await _persist();
  }

  @override
  Widget build(BuildContext context) {
    final memory = _memory;
    final all = memory?.entries ?? <MemoryEntry>[];
    final entries =
        all.where((e) => e.uses >= kFrequentUses || e.favorite).toList()
          ..sort((a, b) {
            if (a.favorite != b.favorite) return a.favorite ? -1 : 1;
            final byUses = b.uses.compareTo(a.uses);
            return byUses != 0 ? byUses : b.lastAt.compareTo(a.lastAt);
          });
    final hidden = all.length - entries.length;
    final scheme = Theme.of(context).colorScheme;
    return PatternBackground(
        pattern: BgPattern.circuit,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            title: ScrambleText(T.get('smartMemory')),
            actions: [
              IconButton(
                  tooltip: T.get('smartMemoryRebuild'),
                  onPressed: memory == null ? null : _rebuild,
                  icon: const Icon(Icons.refresh_rounded)),
              IconButton(
                  tooltip: T.get('smartMemoryReset'),
                  onPressed: memory == null || memory.isEmpty ? null : _reset,
                  icon: const Icon(Icons.delete_sweep_rounded)),
            ],
          ),
          body: ContentWidth(
              child: _failed
                  ? Center(
                      child: StateMessage(
                          kind: StateKind.error,
                          title: T.get('smartMemoryError'),
                          message: T.get('loadErrorHint')))
                  : memory == null
                      ? const Center(child: CircularProgressIndicator())
                      : entries.isEmpty
                          ? _empty(scheme, hidden)
                          : ListView(
                              padding: EdgeInsets.fromLTRB(16, 8, 16,
                                  24 + MediaQuery.paddingOf(context).bottom),
                              children: [
                                Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(4, 0, 4, 12),
                                  child: Text(
                                    [
                                      T.count('frequentHint', kFrequentUses),
                                      if (hidden > 0)
                                        T
                                            .get('frequentHidden')
                                            .replaceAll('{n}', '$hidden'),
                                    ].join(' · '),
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: scheme.onSurfaceVariant),
                                  ),
                                ),
                                for (final e in entries) _card(e, scheme),
                              ],
                            )),
        ));
  }

  Widget _empty(ColorScheme scheme, int hidden) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.local_fire_department_rounded,
                  size: 56, color: scheme.outline),
              const SizedBox(height: 12),
              Text(T.get('smartMemoryEmpty'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(T.get('smartMemoryEmptyHint'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.onSurfaceVariant)),
              if (hidden > 0) ...[
                const SizedBox(height: 10),
                Text(T.count('frequentHidden', hidden),
                    style: TextStyle(
                        fontSize: 12, color: scheme.onSurfaceVariant)),
              ],
            ],
          ),
        ),
      );

  void _delete(MemoryEntry e) {
    _memory!.remove(e.key);
    _persist();
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(
        content: Text(T.get('smartMemoryDeleted').replaceAll('{t}', e.title)),
        action: SnackBarAction(
          label: T.get('undo'),
          onPressed: () {
            _memory!.restore(e);
            _persist();
          },
        ),
      ));
  }

  Widget _card(MemoryEntry e, ColorScheme scheme) {
    final typical = e.typicalPriceSatang;
    final color = CategoryStyle.categoryColor(e.category ?? '');
    Widget chip(IconData icon, String text, {Color? tint}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: (tint ?? scheme.onSurfaceVariant).withValues(alpha: .1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 13, color: tint ?? scheme.onSurfaceVariant),
            const SizedBox(width: 4),
            Flexible(
              child: Text(text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: tint ?? scheme.onSurfaceVariant)),
            ),
          ]),
        );
    return Dismissible(
      key: ValueKey(e.key),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: scheme.errorContainer,
          borderRadius: BorderRadius.circular(18),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child:
            Icon(Icons.delete_outline_rounded, color: scheme.onErrorContainer),
      ),
      onDismissed: (_) => _delete(e),
      child: Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _edit(e),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: color.withValues(alpha: .18),
                  child: Icon(CategoryStyle.categoryIcon(e.category ?? ''),
                      color: color, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(e.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      Wrap(spacing: 6, runSpacing: 6, children: [
                        chip(Icons.local_fire_department_rounded,
                            '${e.uses} ${T.get('smartMemoryUses')}',
                            tint: scheme.primary),
                        if (typical != null)
                          chip(Icons.sell_rounded,
                              '${Money.symbol}${Money.toBaht(typical).toStringAsFixed(2)}'),
                        if (e.category != null)
                          chip(Icons.label_outline_rounded, e.category!),
                        if (e.payment != null)
                          chip(
                              Icons.account_balance_wallet_rounded, e.payment!),
                      ]),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: T.get('smartMemoryStar'),
                  icon: Icon(
                      e.favorite
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      color: e.favorite ? Colors.amber : null),
                  onPressed: () {
                    _memory!.toggleFavorite(e.key);
                    _persist();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
