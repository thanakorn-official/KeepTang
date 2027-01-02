import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/models/transaction_model.dart';
import 'package:keeptang/services/slips/receipt_items_parser.dart';
import 'package:keeptang/services/smart_memory_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final now = DateTime(2026, 12, 7, 12, 30);

  group('SmartMemory', () {
    SmartMemory seeded() {
      final m = SmartMemory();
      for (var i = 0; i < 4; i++) {
        m.learn(
            title: 'ข้าวมันไก่',
            amountSatang: 5000,
            isExpense: true,
            at: DateTime(2026, 11, 1 + i, 12),
            category: 'อาหาร',
            payment: 'เงินสด');
      }
      m.learn(
          title: 'ข้าวมันไก่',
          amountSatang: 6000,
          isExpense: true,
          at: DateTime(2026, 12, 1, 12),
          category: 'อาหาร',
          payment: 'KBank');
      return m;
    }

    test('remembers category, payment and both prices', () {
      final e = seeded().find('  ข้าวมันไก่ ')!;
      expect(e.uses, 5);
      expect(e.lastAmountSatang, 6000);
      expect(e.frequentPriceSatang, 5000);
      expect(e.payment, 'KBank');
      expect(e.category, 'อาหาร');
    });

    test('suggests by prefix then substring, never invents', () {
      final m = seeded();
      expect(m.suggest('ข้าว').single.title, 'ข้าวมันไก่');
      expect(m.suggest('มันไก่').single.title, 'ข้าวมันไก่');
      expect(m.suggest('pizza'), isEmpty);
      expect(m.suggest(''), isEmpty);
    });

    test('flags a price far from the usual only with enough samples', () {
      final m = seeded();
      final e = m.find('ข้าวมันไก่')!;
      expect(m.checkPrice(e, 5500), isNull);
      expect(m.checkPrice(e, 25000)!.verdict, PriceVerdict.high);
      expect(m.checkPrice(e, 1000)!.verdict, PriceVerdict.low);
      final fresh = SmartMemory()
        ..learn(title: 'กาแฟ', amountSatang: 6000, isExpense: true, at: now);
      expect(fresh.checkPrice(fresh.find('กาแฟ')!, 90000), isNull);
    });

    test('learns from history but skips transfers and hidden rows', () {
      final m = SmartMemory()
        ..learnFromHistory([
          TransactionModel(
              id: '1',
              title: 'กาแฟ',
              amount: 65,
              date: DateTime(2026, 12, 1),
              isExpense: true,
              category: 'อาหาร'),
          TransactionModel(
              id: '2',
              title: 'โอน',
              amount: 100,
              date: DateTime(2026, 12, 1),
              isExpense: true,
              category: 'transfer'),
          TransactionModel(
              id: '3',
              title: 'ซ่อน',
              amount: 10,
              date: DateTime(2026, 12, 1),
              isExpense: true,
              category: 'อาหาร',
              hiddenFromDashboard: true),
        ]);
      expect(m.length, 1);
      expect(m.bootstrapped, isTrue);
      expect(m.find('กาแฟ')!.lastAmountSatang, 6500);
    });

    test('detects a monthly item that is due', () {
      final m = SmartMemory();
      for (final d in [
        DateTime(2026, 9, 5),
        DateTime(2026, 10, 5),
        DateTime(2026, 11, 5),
      ]) {
        m.learn(
            title: 'ค่าเน็ต',
            amountSatang: 59900,
            isExpense: true,
            at: d,
            category: 'บิล/ค่าใช้จ่าย');
      }
      final due = m.recurring(DateTime(2026, 12, 4));
      expect(due.single.entry.title, 'ค่าเน็ต');
      expect(due.single.intervalDays, closeTo(30, 1));
      expect(m.recurring(DateTime(2026, 11, 8)), isEmpty);
    });

    test('edit, favourite, remove, clear and JSON round trip', () {
      final m = seeded();
      m.toggleFavorite('ข้าวมันไก่');
      m.edit('ข้าวมันไก่', title: 'ข้าวมันไก่ตอน', category: 'อื่นๆ');
      expect(m.find('ข้าวมันไก่'), isNull);
      final e = m.find('ข้าวมันไก่ตอน')!;
      expect(e.category, 'อื่นๆ');
      expect(e.favorite, isTrue);
      expect(e.uses, 5);

      final copy = SmartMemory.decode(m.encode());
      expect(copy.find('ข้าวมันไก่ตอน')!.prices, e.prices);
      expect(copy.find('ข้าวมันไก่ตอน')!.favorite, isTrue);

      m.remove('ข้าวมันไก่ตอน');
      expect(m.isEmpty, isTrue);
      m.learn(title: 'x', amountSatang: 100, isExpense: true, at: now);
      m.clear();
      expect(m.isEmpty, isTrue);
    });

    test('a damaged blob never throws', () {
      expect(SmartMemory.decode('not json').isEmpty, isTrue);
      expect(SmartMemory.decode(null).isEmpty, isTrue);
      expect(SmartMemory.decode('{"items":[1,2,{"k":1}]}').isEmpty, isTrue);
    });
  });

  group('SmartMemory edits', () {
    test('unlearn takes one save back out and drops empty entries', () {
      final m = SmartMemory();
      final at = DateTime(2026, 3, 2, 12);
      m.learn(title: 'Coffee', amountSatang: 6000, isExpense: true, at: at);
      m.learn(
          title: 'Coffee',
          amountSatang: 6500,
          isExpense: true,
          at: at.add(const Duration(days: 1)));
      m.unlearn(title: 'Coffee', amountSatang: 6000, at: at);
      expect(m.find('Coffee')!.uses, 1);
      expect(m.find('Coffee')!.prices.containsKey(6000), isFalse);
      m.unlearn(
          title: 'Coffee',
          amountSatang: 6500,
          at: at.add(const Duration(days: 1)));
      expect(m.find('Coffee'), isNull);
      // Unknown values are ignored, not an error.
      m.unlearn(title: 'Nothing', amountSatang: 1, at: at);
    });

    test('slip placeholder titles are not remembered', () {
      final m = SmartMemory()
        ..learn(
            title: 'รายการจากสลิป',
            amountSatang: 20000,
            isExpense: true,
            at: DateTime(2026, 3, 2));
      expect(m.isEmpty, isTrue);
      // The fixed title the slip import now uses is a placeholder too.
      for (final t in ['จากสลิป', 'From slip']) {
        m.learn(
            title: t,
            amountSatang: 20000,
            isExpense: true,
            at: DateTime(2026, 3, 2));
      }
      expect(m.isEmpty, isTrue);
      // A copy saved by an older version is cleaned when it is loaded.
      final old = SmartMemory.decode(
          '{"boot":true,"items":[{"key":"${SmartMemory.normalize('รายการจากสลิป')}","title":"รายการจากสลิป","isExpense":true,"uses":3,"prices":{"20000":3}}]}');
      expect(old.isEmpty, isTrue);
    });

    test('reset empties the memory and survives encode/decode', () {
      final m = SmartMemory()
        ..learn(
            title: 'Tea',
            amountSatang: 3000,
            isExpense: true,
            at: DateTime(2026, 3, 2));
      m.clear();
      expect(SmartMemory.decode(m.encode()).isEmpty, isTrue);
    });
  });

  group('ReceiptItemsParser', () {
    test('reads product lines and ignores totals', () {
      const text = '''
ร้านสะดวกซื้อ สาขา 123
วันที่ 05/12/2026 10:22
นมสด 1 ลิตร     42.00
2 x ขนมปัง      35.00     70.00
กาแฟกระป๋อง       15.00
รวมทั้งสิ้น        127.00
VAT 7%            8.31
เงินสด           200.00
เงินทอน           73.00
''';
      final items = ReceiptItemsParser.parse(text);
      expect(
          items.map((i) => i.name), ['นมสด 1 ลิตร', 'ขนมปัง', 'กาแฟกระป๋อง']);
      expect(items.map((i) => i.total), [42.0, 70.0, 15.0]);
      expect(items[1].quantity, 2);
      expect(items[1].unitPrice, 35.0);
    });

    test('no products means no items', () {
      expect(
          ReceiptItemsParser.parse('โอนเงินสำเร็จ\nจำนวน 500.00 บาท'), isEmpty);
      expect(ReceiptItemsParser.parse(''), isEmpty);
    });
  });

  test('the carried balance is never offered as something to buy again',
      () async {
    final memory = SmartMemory()
      ..learnFromHistory([
        TransactionModel(
            id: 'fill_a1',
            title: 'รายรับที่ไม่พบในสลิป (ยอดยกมา)',
            amount: 12500,
            date: DateTime(2026, 12, 1),
            isExpense: false,
            category: 'ไม่ระบุ',
            balanceFillFor: 'a1'),
      ]);
    expect(memory.length, 0);

    // One that an earlier version has learned already is forgotten.
    final old = SmartMemory()
      ..learn(
          title: 'รายรับที่ไม่พบในสลิป (ยอดยกมา)',
          amountSatang: 1250000,
          isExpense: false,
          at: DateTime(2026, 12, 1),
          category: 'ไม่ระบุ',
          payment: 'KBank')
      ..learn(
          title: 'กาแฟเย็น',
          amountSatang: 6500,
          isExpense: true,
          at: DateTime(2026, 12, 2),
          category: 'อาหาร',
          payment: 'KBank');
    SharedPreferences.setMockInitialValues(
        {SmartMemoryStore.key: old.encode()});
    final loaded = await SmartMemoryStore.load();
    expect(loaded.length, 1);
    expect(loaded.suggest('กาแฟ'), hasLength(1));
  });
}
