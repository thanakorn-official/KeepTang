import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:keeptang/models/transaction_model.dart';
import 'package:keeptang/services/transaction_list_query.dart';
import 'package:keeptang/utils/account_style.dart';
import 'package:keeptang/utils/category_style.dart';

TransactionModel tx(
  String id,
  String title,
  double amount,
  DateTime date, {
  bool expense = true,
  String category = 'อาหาร',
  String payment = 'cash',
  String reference = '',
}) =>
    TransactionModel(
      id: id,
      title: title,
      amount: amount,
      date: date,
      isExpense: expense,
      category: category,
      paymentMethod: payment,
      referenceNumber: reference,
    );

void main() {
  setUpAll(() async {
    await initializeDateFormatting('th');
    await initializeDateFormatting('en');
  });

  final all = [
    tx('a', 'Coffee', 65, DateTime(2026, 3, 2)),
    tx('b', 'Salary', 30000, DateTime(2026, 3, 25),
        expense: false, category: 'เงินเดือน/รายรับ', payment: 'kbank'),
    tx('c', 'Taxi', 120.5, DateTime(2026, 2, 10),
        category: 'เดินทาง',
        payment: 'kbank',
        reference: '016306131040APM05695'),
    tx('d', 'Move', 500, DateTime(2025, 12, 31), category: 'transfer'),
  ];

  group('filtering', () {
    test('by kind', () {
      const q = TransactionListQuery(types: {'income'});
      expect(q.filterAndSort(all).map((t) => t.id), ['b']);
      const e = TransactionListQuery(types: {'expense'});
      expect(e.filterAndSort(all).map((t) => t.id), ['a', 'c']);
      const t = TransactionListQuery(types: {'transfer'});
      expect(t.filterAndSort(all).map((t) => t.id), ['d']);
    });

    test('by category and payment only when the filter is active', () {
      const inactive = TransactionListQuery(categories: {'เดินทาง'});
      expect(inactive.filterAndSort(all), hasLength(4));
      const active = TransactionListQuery(
          categories: {'เดินทาง'}, categoryFilterActive: true);
      expect(active.filterAndSort(all).map((t) => t.id), ['c']);
      const pay =
          TransactionListQuery(payments: {'kbank'}, paymentFilterActive: true);
      expect(pay.filterAndSort(all).map((t) => t.id), ['b', 'c']);
    });

    test('a payment page scope overrides the payment filter', () {
      const q =
          TransactionListQuery(payments: {'cash'}, paymentFilterActive: true);
      expect(q.filterAndSort(all, paymentScope: 'kbank').map((t) => t.id),
          ['b', 'c']);
    });
  });

  group('search', () {
    test('matches title, reference, formatted and raw amounts', () {
      TransactionListQuery q(String s) => TransactionListQuery(search: s);
      expect(q('coff').filterAndSort(all).map((t) => t.id), ['a']);
      expect(q('APM05695').filterAndSort(all).map((t) => t.id), ['c']);
      expect(q('30,000').filterAndSort(all).map((t) => t.id), ['b']);
      expect(q('฿120.50').filterAndSort(all).map((t) => t.id), ['c']);
      expect(q('2026-02-10').filterAndSort(all).map((t) => t.id), ['c']);
      expect(q('zzz').filterAndSort(all), isEmpty);
      expect(q(' ').filterAndSort(all), isEmpty);
    });
  });

  group('sorting', () {
    List<String> ids(String order) => TransactionListQuery(sortOrder: order)
        .filterAndSort(all)
        .map((t) => t.id)
        .toList();

    test('each order', () {
      expect(ids('newest'), ['b', 'a', 'c', 'd']);
      expect(ids('oldest'), ['d', 'c', 'a', 'b']);
      expect(ids('highest'), ['b', 'd', 'c', 'a']);
      expect(ids('lowest'), ['a', 'c', 'd', 'b']);
    });
  });

  group('grouping', () {
    test('none keeps a flat list', () {
      const q = TransactionListQuery(groupType: 'none');
      expect(q.buildItems(all), all);
    });

    test('monthly groups newest month first', () {
      const q = TransactionListQuery(locale: 'en');
      final items = q.buildItems(q.filterAndSort(all));
      final headers = items.whereType<String>().toList();
      expect(headers, hasLength(3));
      expect(headers.first, 'March 2026');
      expect(headers.last, 'December 2025');
      expect(items.whereType<TransactionModel>(), hasLength(4));
    });

    test('oldest order reverses the groups', () {
      const q = TransactionListQuery(sortOrder: 'oldest', locale: 'en');
      final headers =
          q.buildItems(q.filterAndSort(all)).whereType<String>().toList();
      expect(headers.first, 'December 2025');
      expect(headers.last, 'March 2026');
    });

    test('weekly groups start on Monday and label the week', () {
      const q = TransactionListQuery(groupType: 'weekly', locale: 'en');
      // 2026-03-02 is a Monday; 2026-03-25 a Wednesday.
      expect(q.groupKey(all[0]), '02/03/2026');
      expect(q.groupKey(all[1]), '23/03/2026');
      expect(q.groupHeader('02/03/2026'), '2 - 8 Mar 2026');
      expect(q.groupHeader('30/03/2026'), '30 Mar - 5 Apr 2026');
      expect(q.groupHeader('29/12/2025'), '29 Dec 2025 - 4 Jan 2026');
    });

    test('an entry says only what its group does not', () {
      final at = DateTime(2026, 3, 2, 8, 5);
      String when(String type) =>
          TransactionListQuery(groupType: type, locale: 'en').when(at);
      expect(when('daily'), '08:05');
      expect(when('monthly'), '2 Mar 08:05');
      expect(when('none'), '2 Mar 2026 08:05');
      const daily = TransactionListQuery(groupType: 'daily', locale: 'en');
      expect(daily.groupHeader('02/03/2026'), 'Monday 2 Mar 2026');
    });

    test('yearly keys compare numerically', () {
      const q = TransactionListQuery(groupType: 'yearly', locale: 'en');
      expect(q.compareGroupKeys('2025', '2026'), greaterThan(0));
    });
  });

  group('CategoryStyle', () {
    test('known and unknown categories', () {
      expect(CategoryStyle.categoryIcon('อาหาร'), Icons.restaurant_rounded);
      expect(CategoryStyle.categoryColor('อาหาร'), Colors.orange);
      expect(CategoryStyle.categoryIcon('transfer'), Icons.swap_horiz_rounded);
      expect(CategoryStyle.categoryIcon('something else'), Icons.label_rounded);
      expect(CategoryStyle.categoryColor('something else'), Colors.blueGrey);
    });

    test('no sign is offered twice for an account', () {
      expect(accountIconChoices.toSet().length, accountIconChoices.length);
    });

    test('payments by id, Thai name and bank keyword', () {
      expect(CategoryStyle.paymentIcon('cash'), Icons.payments_rounded);
      expect(CategoryStyle.paymentIcon('ธนาคารกสิกรไทย'),
          Icons.account_balance_rounded);
      expect(CategoryStyle.paymentIcon('TrueMoney Wallet'),
          Icons.account_balance_wallet_rounded);
      for (final bank in ['SCB', 'กรุงไทย', 'ออมสิน', 'UOB']) {
        expect(CategoryStyle.paymentIcon(bank), Icons.account_balance_rounded,
            reason: bank);
      }
      for (final wallet in ['ShopeePay', 'ทรูมันนี่', 'กระเป๋าใหญ่']) {
        expect(CategoryStyle.paymentIcon(wallet),
            Icons.account_balance_wallet_rounded,
            reason: wallet);
      }
      expect(CategoryStyle.paymentIcon('Cash'), Icons.payments_rounded);
      // The bank's own colour, however its name is written.
      final kbank = CategoryStyle.bankColors['KBank'];
      expect(CategoryStyle.paymentColor('KBank'), kbank);
      expect(CategoryStyle.paymentColor('ธนาคารกสิกรไทย'), kbank);
      expect(CategoryStyle.paymentColor('paotang'),
          CategoryStyle.bankColors['PaoTang']);
      expect(CategoryStyle.paymentColor('ไม่ระบุ'), Colors.grey);
    });
  });
}
