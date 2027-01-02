import 'package:flutter/material.dart';

/// Default icon and colour of the built-in categories and payment methods.
class CategoryStyle {
  CategoryStyle._();

  static IconData categoryIcon(String category) {
    switch (category) {
      case 'transfer':
        return Icons.swap_horiz_rounded;
      case 'อาหาร':
        return Icons.restaurant_rounded;
      case 'เดินทาง':
        return Icons.directions_car_rounded;
      case 'ช้อปปิ้ง':
        return Icons.shopping_bag_rounded;
      case 'บิล/ค่าใช้จ่าย':
        return Icons.receipt_rounded;
      case 'เงินเดือน/รายรับ':
        return Icons.account_balance_wallet_rounded;
      case 'ความบันเทิง':
        return Icons.movie_rounded;
      case 'สุขภาพ/พยาบาล':
        return Icons.medical_services_rounded;
      case 'ที่อยู่อาศัย':
        return Icons.home_rounded;
      case 'การศึกษา':
        return Icons.school_rounded;
      case 'การลงทุน':
        return Icons.trending_up_rounded;
      case 'อื่นๆ':
        return Icons.category_rounded;
      case 'ไม่ระบุ':
        return Icons.help_outline_rounded;
      default:
        return Icons.label_rounded;
    }
  }

  static Color categoryColor(String category) {
    switch (category) {
      case 'transfer':
        return Colors.blueGrey;
      case 'อาหาร':
        return Colors.orange;
      case 'เดินทาง':
        return Colors.blue;
      case 'ช้อปปิ้ง':
        return Colors.purple;
      case 'บิล/ค่าใช้จ่าย':
        return Colors.redAccent;
      case 'เงินเดือน/รายรับ':
        return Colors.green;
      case 'ความบันเทิง':
        return Colors.pink;
      case 'สุขภาพ/พยาบาล':
        return Colors.cyan;
      case 'ที่อยู่อาศัย':
        return Colors.brown;
      case 'การศึกษา':
        return Colors.indigo;
      case 'การลงทุน':
        return Colors.teal;
      case 'ไม่ระบุ':
        return Colors.grey;
      default:
        return Colors.blueGrey;
    }
  }

  /// The sign an account starts with, until the user picks one: a bank's,
  /// a wallet's or that of cash, known from its name as its colour is.
  static IconData paymentIcon(String payment) {
    if (_isCash(payment)) return Icons.payments_rounded;
    final brand = _brandOf(payment);
    if (brand == 'PromptPay') return Icons.qr_code_scanner_rounded;
    if (brand == 'PaoTang') return Icons.wallet_rounded;
    if (brand != null && !_walletBrands.contains(brand) ||
        payment.contains('ธนาคาร') ||
        payment.toLowerCase().contains('bank')) {
      return Icons.account_balance_rounded;
    }
    return Icons.account_balance_wallet_rounded;
  }

  /// The colour an account starts with, until the user picks one: its
  /// bank's, the same on the main page's chart as on the accounts page.
  static Color paymentColor(String payment) {
    if (payment == 'ไม่ระบุ') return Colors.grey;
    if (_isCash(payment)) return cashColor;
    final brand = _brandOf(payment);
    if (brand != null) return bankColors[brand]!;
    // Any other name: always the same colour for the same name.
    final sum = payment.toLowerCase().codeUnits.fold(0, (a, b) => a + b);
    return _otherPaymentColors[sum % _otherPaymentColors.length];
  }

  static bool _isCash(String payment) =>
      payment.toLowerCase().contains('cash') || payment.contains('เงินสด');

  /// The bank or wallet an account is named after, a key of [bankColors].
  static String? _brandOf(String payment) {
    final lower = payment.toLowerCase();
    for (final brand in bankColors.keys) {
      if (lower.contains(brand.toLowerCase())) return brand;
    }
    for (final (name, brand) in _thaiBankNames) {
      if (lower.contains(name)) return brand;
    }
    return null;
  }

  static const _walletBrands = {
    'TrueMoney',
    'PromptPay',
    'LINE Pay',
    'ShopeePay',
    'PaoTang',
    'Rabbit',
  };

  /// Not green, which is what the most used bank already is.
  static const cashColor = Color(0xFF795548);

  /// Brand colours for the banks/wallets the slip reader recognises.
  static const bankColors = <String, Color>{
    'KBank': Color(0xFF138F2D),
    'SCB': Color(0xFF4E2E7F),
    'Krungthai': Color(0xFF1BA5E0),
    'Bangkok Bank': Color(0xFF1E4598),
    'Krungsri': Color(0xFFC99700),
    'TTB': Color(0xFFEF6C00),
    'GSB': Color(0xFFEB198D),
    'CIMB': Color(0xFF7B1E2B),
    'UOB': Color(0xFF0B3A82),
    'KKP': Color(0xFF2E7D93),
    'TrueMoney': Color(0xFFFF7A00),
    'PromptPay': Color(0xFF1D4F91),
    'LINE Pay': Color(0xFF06A94D),
    'ShopeePay': Color(0xFFEE4D2D),
    'PaoTang': Color(0xFF0E8FA3),
    'Rabbit': Color(0xFFE5398B),
  };

  static const _thaiBankNames = <(String, String)>[
    ('กสิกร', 'KBank'),
    ('kasikorn', 'KBank'),
    ('ไทยพาณิชย์', 'SCB'),
    ('กรุงไทย', 'Krungthai'),
    ('ธนาคารกรุงเทพ', 'Bangkok Bank'),
    ('กรุงศรี', 'Krungsri'),
    ('ทหารไทย', 'TTB'),
    ('ออมสิน', 'GSB'),
    ('ทรูมันนี่', 'TrueMoney'),
    ('พร้อมเพย์', 'PromptPay'),
    ('เป๋าตัง', 'PaoTang'),
  ];

  static const _otherPaymentColors = <Color>[
    Colors.teal,
    Colors.redAccent,
    Colors.blueGrey,
    Colors.indigo,
    Colors.pink,
  ];
}
