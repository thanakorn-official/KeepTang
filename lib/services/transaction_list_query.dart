import 'package:intl/intl.dart';

import '../models/transaction_model.dart';
import '../utils/l10n.dart';
import '../utils/shown_name.dart';

/// Filtering, searching, sorting and grouping of the dashboard's transaction
/// list, kept apart from the screen so it can be tested without a widget tree.
class TransactionListQuery {
  const TransactionListQuery({
    this.types = const {'income', 'expense', 'transfer'},
    this.categories = const {},
    this.categoryFilterActive = false,
    this.payments = const {},
    this.paymentFilterActive = false,
    this.search = '',
    this.sortOrder = 'newest',
    this.groupType = 'monthly',
    this.locale = 'th',
    this.knownCategories,
    this.knownPayments,
  });

  /// The name every entry whose category / account no longer exists is filed
  /// under (for example after its account was deleted).
  static const unspecified = 'ไม่ระบุ';

  /// Categories / accounts that currently exist; null = take names as they
  /// are. A name outside the set counts as [unspecified].
  final Set<String>? knownCategories;
  final Set<String>? knownPayments;

  String categoryOf(TransactionModel tx) {
    final known = knownCategories;
    if (known == null || tx.category == 'transfer') return tx.category;
    return known.contains(tx.category) ? tx.category : unspecified;
  }

  String paymentOf(TransactionModel tx) {
    final known = knownPayments;
    if (known == null) return tx.paymentMethod;
    return known.contains(tx.paymentMethod) ? tx.paymentMethod : unspecified;
  }

  final Set<String> types;
  final Set<String> categories;
  final bool categoryFilterActive;
  final Set<String> payments;
  final bool paymentFilterActive;
  final String search;

  /// newest | oldest | highest | lowest
  final String sortOrder;

  /// none | daily | weekly | monthly | yearly
  final String groupType;
  final String locale;

  bool matches(TransactionModel tx, {String? paymentScope}) {
    if (tx.category == 'transfer') {
      if (!types.contains('transfer')) return false;
    } else if (tx.isExpense) {
      if (!types.contains('expense')) return false;
    } else if (!types.contains('income')) {
      return false;
    }
    if (categoryFilterActive && !categories.contains(categoryOf(tx))) {
      return false;
    }
    if (paymentScope == null &&
        paymentFilterActive &&
        !payments.contains(paymentOf(tx))) {
      return false;
    }
    if (paymentScope != null && paymentOf(tx) != paymentScope) {
      return false;
    }
    return matchesSearch(tx);
  }

  bool matchesSearch(TransactionModel tx) {
    final query = search.toLowerCase();
    if (query.isEmpty) return true;

    final grouped = NumberFormat.decimalPattern(locale).format(tx.amount);
    final searchable = [
      tx.title,
      tx.category,
      shownName(tx.category),
      tx.paymentMethod,
      tx.amount.toString(),
      grouped,
      DateFormat('dd/MM/yyyy', locale).format(tx.date),
      DateFormat('yyyy-MM-dd').format(tx.date),
      tx.id,
      tx.invoiceNo,
      tx.referenceNumber,
      tx.customerName,
      tx.taxId,
      tx.branchCode,
    ];
    if (searchable.any((value) => value.toLowerCase().contains(query))) {
      return true;
    }

    final normalized = query.replaceAll(RegExp(r'[,฿$ ]'), '');
    if (normalized.isEmpty) return false;
    return [tx.amount.toString(), tx.amount.toStringAsFixed(2), grouped]
        .any((amount) => amount.replaceAll(',', '').contains(normalized));
  }

  List<TransactionModel> filterAndSort(
    List<TransactionModel> transactions, {
    String? paymentScope,
  }) {
    final result = transactions
        .where((tx) => matches(tx, paymentScope: paymentScope))
        .toList();
    result.sort((a, b) {
      switch (sortOrder) {
        case 'newest':
          return b.date.compareTo(a.date);
        case 'oldest':
          return a.date.compareTo(b.date);
        case 'highest':
          return b.amount.compareTo(a.amount);
        case 'lowest':
          return a.amount.compareTo(b.amount);
        default:
          return 0;
      }
    });
    return result;
  }

  String groupKey(TransactionModel tx) {
    switch (groupType) {
      case 'daily':
        return DateFormat('dd/MM/yyyy', locale).format(tx.date);
      case 'weekly':
        final startOfWeek =
            tx.date.subtract(Duration(days: tx.date.weekday - 1));
        return DateFormat('dd/MM/yyyy', locale).format(startOfWeek);
      case 'monthly':
        return DateFormat('MM/yyyy', locale).format(tx.date);
      default:
        return DateFormat('yyyy', locale).format(tx.date);
    }
  }

  int compareGroupKeys(String a, String b) {
    switch (groupType) {
      case 'daily':
      case 'weekly':
        final format = DateFormat('dd/MM/yyyy', locale);
        return format.parse(b).compareTo(format.parse(a));
      case 'monthly':
        final format = DateFormat('MM/yyyy', locale);
        return format.parse(b).compareTo(format.parse(a));
      case 'yearly':
        return int.parse(b).compareTo(int.parse(a));
      default:
        return 0;
    }
  }

  String groupHeader(String key) {
    switch (groupType) {
      case 'daily':
        return '${T.get('date_prefix')} $key';
      case 'weekly':
        final start = DateFormat('dd/MM/yyyy', locale).parse(key);
        final end = start.add(const Duration(days: 6));
        return '${T.get('week_prefix')} $key - '
            '${DateFormat('dd/MM/yyyy', locale).format(end)}';
      case 'monthly':
        return '${T.get('month_prefix')} $key';
      case 'yearly':
        return '${T.get('year_prefix')} $key';
      default:
        return key;
    }
  }

  /// Transactions interleaved with their group header strings.
  List<dynamic> buildItems(List<TransactionModel> transactions) {
    if (groupType == 'none' || transactions.isEmpty) return transactions;
    final grouped = <String, List<TransactionModel>>{};
    for (final tx in transactions) {
      grouped.putIfAbsent(groupKey(tx), () => []).add(tx);
    }
    var keys = grouped.keys.toList()..sort(compareGroupKeys);
    if (sortOrder == 'oldest') keys = keys.reversed.toList();

    final items = <dynamic>[];
    for (final key in keys) {
      items.add(groupHeader(key));
      items.addAll(grouped[key]!);
    }
    return items;
  }
}
