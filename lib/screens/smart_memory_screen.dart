import 'package:flutter/material.dart';

import '../models/transaction_model.dart';
import '../services/guest_service.dart';
import '../services/smart_memory_service.dart';
import '../utils/l10n.dart';
import '../utils/money.dart';
import '../widgets/scramble_text.dart';

/// Lists everything the app has learned from saved transactions and lets the
/// user correct, delete or reset it. Nothing here touches transactions.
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
          content: Text(T
              .get('smartMemoryRebuilt')
              .replaceAll('{n}', '${memory.length}'))));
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
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(T.get('smartMemoryEdit')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
              controller: title,
              decoration: InputDecoration(labelText: T.get('titleLabel'))),
          TextField(
              controller: category,
              decoration: InputDecoration(labelText: T.get('categoryLabel'))),
          TextField(
              controller: payment,
              decoration: InputDecoration(labelText: T.get('paymentLabel'))),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(T.get('cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(T.get('save'))),
        ],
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
    final entries = memory == null
        ? <MemoryEntry>[]
        : (memory.entries..sort((a, b) => b.lastAt.compareTo(a.lastAt)));
    return Scaffold(
      appBar: AppBar(
        title: ScrambleText(T.get('smartMemory')),
        actions: [
          IconButton(
              tooltip: T.get('smartMemoryRebuild'),
              onPressed: memory == null ? null : _rebuild,
              icon: const Icon(Icons.refresh)),
          IconButton(
              tooltip: T.get('smartMemoryReset'),
              onPressed: memory == null || memory.isEmpty ? null : _reset,
              icon: const Icon(Icons.delete_sweep_outlined)),
        ],
      ),
      body: _failed
          ? Center(child: Text(T.get('smartMemoryError')))
          : memory == null
              ? const Center(child: CircularProgressIndicator())
              : entries.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(T.get('smartMemoryEmpty'),
                            textAlign: TextAlign.center),
                      ),
                    )
                  : ListView.separated(
                      itemCount: entries.length,
                      separatorBuilder: (_, __) =>
                          const Divider(height: 1, indent: 16),
                      itemBuilder: (_, i) => _tile(entries[i]),
                    ),
    );
  }

  Widget _tile(MemoryEntry e) {
    final typical = e.typicalPriceSatang;
    final parts = <String>[
      if (e.category != null) e.category!,
      if (e.payment != null) e.payment!,
      '${e.uses} ${T.get('smartMemoryUses')}',
      if (typical != null)
        '${T.get('smartMemoryTypical')} ${Money.symbol}${Money.toBaht(typical).toStringAsFixed(2)}',
      if (e.fromSlip) T.get('smartMemoryFromSlip'),
    ];
    return Dismissible(
      key: ValueKey(e.key),
      direction: DismissDirection.endToStart,
      background: Container(
        color: Theme.of(context).colorScheme.errorContainer,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(Icons.delete_outline),
      ),
      onDismissed: (_) {
        _memory!.remove(e.key);
        _persist();
      },
      child: ListTile(
        title: Text(e.title),
        subtitle: Text(parts.join(' · '), maxLines: 2),
        onTap: () => _edit(e),
        trailing: IconButton(
          tooltip: T.get('smartMemoryDelete'),
          icon: Icon(e.favorite ? Icons.star : Icons.star_border,
              color: e.favorite ? Colors.amber : null),
          onPressed: () {
            _memory!.toggleFavorite(e.key);
            _persist();
          },
        ),
      ),
    );
  }
}
