import 'package:flutter/material.dart';

/// Default icon and colour of the built-in categories and payment methods.
class CategoryStyle {
  CategoryStyle._();

  static IconData categoryIcon(String category) {
    switch (category) {
      case 'transfer':
        return Icons.swap_horiz;
      case 'อาหาร':
        return Icons.restaurant;
      case 'เดินทาง':
        return Icons.directions_car;
      case 'ช้อปปิ้ง':
        return Icons.shopping_bag;
      case 'บิล/ค่าใช้จ่าย':
        return Icons.receipt;
      case 'เงินเดือน/รายรับ':
        return Icons.account_balance_wallet;
      case 'ความบันเทิง':
        return Icons.movie;
      case 'สุขภาพ/พยาบาล':
        return Icons.medical_services;
      case 'ที่อยู่อาศัย':
        return Icons.home;
      case 'การศึกษา':
        return Icons.school;
      case 'การลงทุน':
        return Icons.trending_up;
      case 'อื่นๆ':
        return Icons.category;
      case 'ไม่ระบุ':
        return Icons.help_outline;
      default:
        return Icons.label;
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

  static IconData paymentIcon(String payment) {
    final lower = payment.toLowerCase();
    if (payment == 'cash' || payment.contains('เงินสด')) {
      return Icons.payments_outlined;
    }
    if (payment == 'promptpay' || payment.contains('พร้อมเพย์')) {
      return Icons.qr_code_scanner;
    }
    if (payment == 'truemoney' || lower.contains('truemoney')) {
      return Icons.account_balance_wallet;
    }
    if (payment == 'paotang' || payment.contains('เป๋าตัง')) {
      return Icons.wallet;
    }
    if (payment.contains('ธนาคาร') ||
        payment.contains('กสิกร') ||
        lower.contains('bank') ||
        lower.contains('kbank') ||
        lower.contains('kasikorn')) {
      return Icons.account_balance;
    }
    return Icons.account_balance_wallet_outlined;
  }

  static Color paymentColor(String payment) {
    final lower = payment.toLowerCase();
    if (payment.contains('เงินสด')) return Colors.green;
    if (payment.contains('พร้อมเพย์')) return Colors.blue;
    if (payment.contains('กสิกร') ||
        lower.contains('kbank') ||
        lower.contains('kasikorn')) {
      return Colors.green;
    }
    if (payment.contains('ธนาคาร') || lower.contains('bank')) {
      return Colors.blueGrey;
    }
    switch (payment) {
      case 'cash':
        return Colors.green;
      case 'promptpay':
        return Colors.blue;
      case 'truemoney':
        return Colors.orange;
      case 'paotang':
        return Colors.lightBlue;
      case 'ไม่ระบุ':
        return Colors.grey;
      default:
        return Colors.blueGrey;
    }
  }
}
