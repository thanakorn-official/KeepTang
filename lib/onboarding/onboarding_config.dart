import 'package:flutter/material.dart';

import '../main.dart' show languageNotifier;

enum CategoryKind { income, expense }

/// A default category. [name] is the value stored in transactions (the app
/// stores categories by name), [nameEn] is display-only.
class CategorySpec {
  const CategorySpec({
    required this.name,
    required this.nameEn,
    required this.kind,
    required this.icon,
    required this.color,
  });
  final String name;
  final String nameEn;
  final CategoryKind kind;
  final IconData icon;
  final Color color;

  String get label => languageNotifier.value == 'en' ? nameEn : name;
}

/// Everything that is likely to change before branding is finalized lives
/// here. Headline/subtitle are l10n keys so copy can change without touching
/// any screen; the logo comes from the existing `AppLogo` widget.
class OnboardingConfig {
  const OnboardingConfig({
    this.headlineKey = 'obHeadline',
    this.subtitleKey = 'obSubtitle',
    this.brandColor = const Color(0xFF0A665E),
    this.defaultCategories = defaultCategorySpecs,
    this.reservedCategoryName = 'ไม่ระบุ',
  });

  final String headlineKey;
  final String subtitleKey;
  final Color brandColor;
  final List<CategorySpec> defaultCategories;

  /// Name the dashboard always keeps for uncategorised items.
  final String reservedCategoryName;

  static const standard = OnboardingConfig();

  static const defaultCategorySpecs = <CategorySpec>[
    CategorySpec(
        name: 'อาหาร',
        nameEn: 'Food',
        kind: CategoryKind.expense,
        icon: Icons.restaurant_rounded,
        color: Colors.orange),
    CategorySpec(
        name: 'เดินทาง',
        nameEn: 'Transport',
        kind: CategoryKind.expense,
        icon: Icons.directions_car_rounded,
        color: Colors.blue),
    CategorySpec(
        name: 'ช้อปปิ้ง',
        nameEn: 'Shopping',
        kind: CategoryKind.expense,
        icon: Icons.shopping_bag_rounded,
        color: Colors.purple),
    CategorySpec(
        name: 'บิล/ค่าใช้จ่าย',
        nameEn: 'Bills',
        kind: CategoryKind.expense,
        icon: Icons.receipt_rounded,
        color: Colors.redAccent),
    CategorySpec(
        name: 'ความบันเทิง',
        nameEn: 'Entertainment',
        kind: CategoryKind.expense,
        icon: Icons.movie_rounded,
        color: Colors.pink),
    CategorySpec(
        name: 'สุขภาพ/พยาบาล',
        nameEn: 'Health',
        kind: CategoryKind.expense,
        icon: Icons.medical_services_rounded,
        color: Colors.cyan),
    CategorySpec(
        name: 'ที่อยู่อาศัย',
        nameEn: 'Housing',
        kind: CategoryKind.expense,
        icon: Icons.home_rounded,
        color: Colors.brown),
    CategorySpec(
        name: 'การศึกษา',
        nameEn: 'Education',
        kind: CategoryKind.expense,
        icon: Icons.school_rounded,
        color: Colors.indigo),
    CategorySpec(
        name: 'อื่นๆ',
        nameEn: 'Other',
        kind: CategoryKind.expense,
        icon: Icons.category_rounded,
        color: Colors.blueGrey),
    CategorySpec(
        name: 'เงินเดือน/รายรับ',
        nameEn: 'Salary / Income',
        kind: CategoryKind.income,
        icon: Icons.account_balance_wallet_rounded,
        color: Colors.green),
    CategorySpec(
        name: 'การลงทุน',
        nameEn: 'Investment',
        kind: CategoryKind.income,
        icon: Icons.trending_up_rounded,
        color: Colors.teal),
    CategorySpec(
        name: 'รายได้เสริม',
        nameEn: 'Side income',
        kind: CategoryKind.income,
        icon: Icons.card_giftcard_rounded,
        color: Colors.lightGreen),
  ];
}
