import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/transaction_model.dart';
import '../utils/l10n.dart';
import 'guest_service.dart';

/// Where a remembered value came from, so the UI can say so honestly.
enum MemorySource { history, slip, manual }

/// One remembered item: what the user usually calls it, how much it costs,
/// where it goes. Built only from transactions the user actually saved or
/// confirmed; nothing here is invented.
class MemoryEntry {
  MemoryEntry({
    required this.key,
    required this.title,
    required this.isExpense,
    this.category,
    this.payment,
    this.store,
    Map<int, int>? prices,
    this.lastAmountSatang = 0,
    DateTime? lastAt,
    this.uses = 0,
    List<int>? weekdays,
    List<int>? dayparts,
    List<DateTime>? recent,
    this.favorite = false,
    this.fromSlip = false,
  })  : prices = prices ?? {},
        lastAt = lastAt ?? DateTime.fromMillisecondsSinceEpoch(0),
        weekdays = weekdays ?? List.filled(7, 0),
        dayparts = dayparts ?? List.filled(4, 0),
        recent = recent ?? [];

  /// Normalised title; the identity of the entry.
  final String key;
  String title;
  bool isExpense;
  String? category;
  String? payment;
  String? store;

  /// Observed price (satang) -> times it was saved.
  final Map<int, int> prices;
  int lastAmountSatang;
  DateTime lastAt;
  int uses;

  /// How many saves fell on each weekday (Mon=0) and part of the day
  /// (night, morning, afternoon, evening).
  final List<int> weekdays;
  final List<int> dayparts;

  /// The last few save dates, for spotting a regular rhythm.
  final List<DateTime> recent;
  bool favorite;

  /// At least one save came from a slip the user confirmed.
  bool fromSlip;

  /// The price saved most often (ties go to the newer one).
  int? get frequentPriceSatang {
    if (prices.isEmpty) return null;
    var best = prices.entries.first;
    for (final e in prices.entries) {
      if (e.value > best.value ||
          (e.value == best.value && e.key == lastAmountSatang)) {
        best = e;
      }
    }
    return best.key;
  }

  /// Median of every observed price.
  int? get typicalPriceSatang {
    if (prices.isEmpty) return null;
    final all = <int>[
      for (final e in prices.entries) ...List.filled(e.value, e.key),
    ]..sort();
    final mid = all.length ~/ 2;
    return all.length.isOdd ? all[mid] : ((all[mid - 1] + all[mid]) ~/ 2);
  }

  int get priceSamples => prices.values.fold(0, (a, b) => a + b);

  Map<String, dynamic> toJson() => {
        'k': key,
        't': title,
        'x': isExpense ? 1 : 0,
        if (category != null) 'c': category,
        if (payment != null) 'p': payment,
        if (store != null) 's': store,
        'pr': {for (final e in prices.entries) '${e.key}': e.value},
        'la': lastAmountSatang,
        'at': lastAt.toIso8601String(),
        'u': uses,
        'wd': weekdays,
        'dp': dayparts,
        'rc': [for (final d in recent) d.toIso8601String()],
        if (favorite) 'f': 1,
        if (fromSlip) 'sl': 1,
      };

  static MemoryEntry? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    try {
      List<int> ints(Object? v, int n) {
        final l = (v is List ? v : const []).map((e) => (e as num).toInt());
        final out = l.toList();
        while (out.length < n) {
          out.add(0);
        }
        return out.take(n).toList();
      }

      return MemoryEntry(
        key: raw['k'] as String,
        title: raw['t'] as String,
        isExpense: raw['x'] == 1,
        category: raw['c'] as String?,
        payment: raw['p'] as String?,
        store: raw['s'] as String?,
        prices: {
          for (final e in (raw['pr'] as Map).entries)
            int.parse('${e.key}'): (e.value as num).toInt(),
        },
        lastAmountSatang: (raw['la'] as num).toInt(),
        lastAt: DateTime.parse(raw['at'] as String),
        uses: (raw['u'] as num).toInt(),
        weekdays: ints(raw['wd'], 7),
        dayparts: ints(raw['dp'], 4),
        recent: [
          for (final d in (raw['rc'] as List? ?? const []))
            DateTime.parse(d as String),
        ],
        favorite: raw['f'] == 1,
        fromSlip: raw['sl'] == 1,
      );
    } catch (_) {
      return null;
    }
  }
}

enum PriceVerdict { normal, high, low }

class PriceCheck {
  const PriceCheck(this.verdict, this.typicalSatang);
  final PriceVerdict verdict;
  final int typicalSatang;
}

/// A recurring item that is due (or nearly) according to its own history.
class RecurringHint {
  const RecurringHint(this.entry, this.intervalDays, this.dueIn);
  final MemoryEntry entry;
  final int intervalDays;

  /// Days until it is expected again (negative = overdue).
  final int dueIn;
}

/// Learned item memory. Pure logic: persistence is [SmartMemoryStore]'s job.
class SmartMemory {
  SmartMemory([Iterable<MemoryEntry> entries = const []]) {
    for (final e in entries) {
      if (_placeholderKeys.contains(e.key)) continue;
      _entries[e.key] = e;
    }
  }

  static const maxEntries = 400;
  static const _maxRecent = 8;

  final Map<String, MemoryEntry> _entries = {};

  /// True once history has been folded in, so it is done only once.
  bool bootstrapped = false;

  List<MemoryEntry> get entries => _entries.values.toList();
  bool get isEmpty => _entries.isEmpty;
  int get length => _entries.length;

  static String normalize(String title) => title
      .toLowerCase()
      .replaceAll(RegExp(r'[\s​]+'), ' ')
      // Keep combining marks: Thai vowels and tone marks are \p{M}.
      .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N} ]', unicode: true), '')
      .trim();

  MemoryEntry? find(String title) => _entries[normalize(title)];

  /// Titles the app itself gives to imported slips. They say nothing about
  /// what was bought, so they are never remembered.
  static final _placeholderKeys = {
    normalize('รายการจากสลิป'),
    normalize('Slip transaction'),
    normalize('จากสลิป'),
    normalize('From slip'),
  };

  /// Records one saved transaction. Amount, category, payment and store
  /// replace the "last used" values; every price is counted.
  void learn({
    required String title,
    required int amountSatang,
    required bool isExpense,
    required DateTime at,
    String? category,
    String? payment,
    String? store,
    bool fromSlip = false,
  }) {
    final key = normalize(title);
    if (key.isEmpty || amountSatang <= 0 || _placeholderKeys.contains(key)) {
      return;
    }
    final e = _entries.putIfAbsent(key,
        () => MemoryEntry(key: key, title: title.trim(), isExpense: isExpense));
    e.title = title.trim();
    e.isExpense = isExpense;
    if (category != null && category.isNotEmpty) e.category = category;
    if (payment != null && payment.isNotEmpty) e.payment = payment;
    if (store != null && store.isNotEmpty) e.store = store;
    e.prices[amountSatang] = (e.prices[amountSatang] ?? 0) + 1;
    e.uses++;
    if (!at.isBefore(e.lastAt)) {
      e.lastAt = at;
      e.lastAmountSatang = amountSatang;
    }
    e.weekdays[at.weekday - 1]++;
    e.dayparts[_daypart(at.hour)]++;
    e.recent
      ..add(at)
      ..sort();
    while (e.recent.length > _maxRecent) {
      e.recent.removeAt(0);
    }
    if (fromSlip) e.fromSlip = true;
    _trim();
  }

  /// Takes one earlier save back out (used when the user edits a saved
  /// transaction, so the correction replaces the old value instead of
  /// counting as a second purchase).
  void unlearn({
    required String title,
    required int amountSatang,
    required DateTime at,
  }) {
    final e = _entries[normalize(title)];
    if (e == null) return;
    final count = e.prices[amountSatang];
    if (count == null) return;
    if (count <= 1) {
      e.prices.remove(amountSatang);
    } else {
      e.prices[amountSatang] = count - 1;
    }
    e.uses--;
    if (e.weekdays[at.weekday - 1] > 0) e.weekdays[at.weekday - 1]--;
    final dp = _daypart(at.hour);
    if (e.dayparts[dp] > 0) e.dayparts[dp]--;
    e.recent.removeWhere((d) => d.isAtSameMomentAs(at));
    if (e.uses <= 0 || e.prices.isEmpty) {
      _entries.remove(e.key);
    } else if (e.lastAmountSatang == amountSatang && e.prices.isNotEmpty) {
      e.lastAmountSatang = e.frequentPriceSatang ?? e.lastAmountSatang;
    }
  }

  static int _daypart(int hour) =>
      hour < 6 ? 0 : (hour < 12 ? 1 : (hour < 18 ? 2 : 3));

  void _trim() {
    if (_entries.length <= maxEntries) return;
    final sorted = _entries.values.toList()
      ..sort((a, b) {
        if (a.favorite != b.favorite) return a.favorite ? -1 : 1;
        return b.lastAt.compareTo(a.lastAt);
      });
    for (final e in sorted.skip(maxEntries)) {
      _entries.remove(e.key);
    }
  }

  /// Folds existing transactions in (transfers and hidden ones excluded).
  /// Only newest-last order matters for "last" values.
  void learnFromHistory(Iterable<TransactionModel> transactions) {
    final sorted = transactions
        .where((t) =>
            t.category != 'transfer' &&
            !t.hiddenFromDashboard &&
            // Worked out by the app, never bought or earned.
            !t.isBalanceFill &&
            t.title.trim().isNotEmpty &&
            t.amount > 0)
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    for (final t in sorted) {
      learn(
        title: t.title,
        amountSatang: (t.amount * 100).round(),
        isExpense: t.isExpense,
        at: t.date,
        category: t.category,
        payment: t.paymentMethod,
      );
    }
    bootstrapped = true;
  }

  /// Entries whose title contains [query], best first: exact, then prefix,
  /// then substring; favourites and frequent items win ties.
  List<MemoryEntry> suggest(String query, {int limit = 4}) {
    final q = normalize(query);
    if (q.isEmpty) return const [];
    final scored = <(MemoryEntry, double)>[];
    for (final e in _entries.values) {
      double score;
      if (e.key == q) {
        score = 3;
      } else if (e.key.startsWith(q)) {
        score = 2;
      } else if (e.key.contains(q)) {
        score = 1;
      } else {
        continue;
      }
      score += (e.favorite ? .5 : 0) + (e.uses.clamp(0, 50) / 100);
      scored.add((e, score));
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final s in scored.take(limit)) s.$1];
  }

  List<MemoryEntry> favorites() =>
      _entries.values.where((e) => e.favorite).toList()
        ..sort((a, b) => b.uses.compareTo(a.uses));

  List<MemoryEntry> frequent({int limit = 6}) {
    final l = _entries.values.where((e) => e.uses >= 2).toList()
      ..sort((a, b) => b.uses.compareTo(a.uses));
    return l.take(limit).toList();
  }

  List<MemoryEntry> recentlyUsed({int limit = 6}) {
    final l = _entries.values.toList()
      ..sort((a, b) => b.lastAt.compareTo(a.lastAt));
    return l.take(limit).toList();
  }

  /// Items usually saved on this weekday and part of the day. Needs at
  /// least two matching saves so a one-off never counts as a habit.
  List<MemoryEntry> forNow(DateTime now, {int limit = 4}) {
    final wd = now.weekday - 1;
    final dp = _daypart(now.hour);
    final scored = <(MemoryEntry, int)>[];
    for (final e in _entries.values) {
      final s = e.weekdays[wd] + e.dayparts[dp];
      if (e.weekdays[wd] >= 2 && e.dayparts[dp] >= 2) scored.add((e, s));
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final s in scored.take(limit)) s.$1];
  }

  /// Regular items (3+ saves at a steady rhythm) that are due within
  /// [window] days, e.g. rent every month, internet every month.
  List<RecurringHint> recurring(DateTime now, {int window = 3}) {
    final out = <RecurringHint>[];
    for (final e in _entries.values) {
      if (e.recent.length < 3) continue;
      final gaps = <int>[
        for (var i = 1; i < e.recent.length; i++)
          e.recent[i].difference(e.recent[i - 1]).inDays,
      ]..sort();
      final median = gaps[gaps.length ~/ 2];
      if (median < 5) continue;
      final steady =
          gaps.where((g) => (g - median).abs() <= (median * .2).ceil() + 1);
      if (steady.length < gaps.length - (gaps.length > 3 ? 1 : 0)) continue;
      final dueIn = e.lastAt.add(Duration(days: median)).difference(now).inDays;
      if (dueIn <= window) out.add(RecurringHint(e, median, dueIn));
    }
    out.sort((a, b) => a.dueIn.compareTo(b.dueIn));
    return out;
  }

  /// Flags a price far from the usual one. Only judges once the item has
  /// been saved at least three times.
  PriceCheck? checkPrice(MemoryEntry e, int amountSatang) {
    if (e.priceSamples < 3) return null;
    final typical = e.typicalPriceSatang;
    if (typical == null || typical <= 0) return null;
    final ratio = amountSatang / typical;
    if (ratio >= 2 && amountSatang - typical >= 2000) {
      return PriceCheck(PriceVerdict.high, typical);
    }
    if (ratio <= .5 && typical - amountSatang >= 2000) {
      return PriceCheck(PriceVerdict.low, typical);
    }
    return null;
  }

  // ---- management ---------------------------------------------------

  /// Accepts either an entry's key or its title.
  String _k(String key) => _entries.containsKey(key) ? key : normalize(key);

  void remove(String key) => _entries.remove(_k(key));

  /// Puts back an entry that [remove] took out (undo).
  void restore(MemoryEntry entry) => _entries[entry.key] = entry;

  void clear() {
    _entries.clear();
    bootstrapped = false;
  }

  /// Renames and/or recategorises an entry (the key follows the title).
  void edit(String key, {String? title, String? category, String? payment}) {
    key = _k(key);
    final e = _entries[key];
    if (e == null) return;
    if (category != null) e.category = category;
    if (payment != null) e.payment = payment;
    if (title != null && normalize(title).isNotEmpty) {
      final newKey = normalize(title);
      e.title = title.trim();
      if (newKey != key && !_entries.containsKey(newKey)) {
        _entries.remove(key);
        _entries[newKey] = MemoryEntry(
          key: newKey,
          title: e.title,
          isExpense: e.isExpense,
          category: e.category,
          payment: e.payment,
          store: e.store,
          prices: e.prices,
          lastAmountSatang: e.lastAmountSatang,
          lastAt: e.lastAt,
          uses: e.uses,
          weekdays: e.weekdays,
          dayparts: e.dayparts,
          recent: e.recent,
          favorite: e.favorite,
          fromSlip: e.fromSlip,
        );
      }
    }
  }

  void toggleFavorite(String key) {
    final e = _entries[_k(key)];
    if (e != null) e.favorite = !e.favorite;
  }

  // ---- persistence format --------------------------------------------

  String encode() => jsonEncode({
        'v': 1,
        'boot': bootstrapped,
        'items': [for (final e in _entries.values) e.toJson()],
      });

  static SmartMemory decode(String? raw) {
    final m = SmartMemory();
    if (raw == null) return m;
    try {
      final data = jsonDecode(raw) as Map;
      m.bootstrapped = data['boot'] == true;
      for (final item in (data['items'] as List)) {
        final e = MemoryEntry.tryFromJson(item);
        if (e != null && !_placeholderKeys.contains(e.key)) {
          m._entries[e.key] = e;
        }
      }
    } catch (_) {
      // A damaged blob must never break adding a transaction: start empty.
      return SmartMemory();
    }
    return m;
  }
}

/// Loads and saves [SmartMemory] in the workspace's synced preferences,
/// separate from the real transaction history, one copy per workspace.
class SmartMemoryStore {
  SmartMemoryStore._();

  static const key = 'app_smart_memory_v1';

  static Future<SmartMemory> load([SharedPreferences? p]) async {
    final prefs = p ?? await SharedPreferences.getInstance();
    final memory = SmartMemory.decode(
        prefs.getString(GuestService.workspacePreferenceKey(key)));
    // Earlier versions learned the carried balance as if it were bought.
    for (final fill in const ['balanceFillIncome', 'balanceFillExpense']) {
      T.inEveryLanguage(fill).forEach(memory.remove);
    }
    return memory;
  }

  static Future<void> save(SmartMemory memory) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        GuestService.workspacePreferenceKey(key), memory.encode());
    await GuestService.saveCustomSettings();
  }
}
