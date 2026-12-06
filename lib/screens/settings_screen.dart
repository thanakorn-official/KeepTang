import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

import '../main.dart';
import '../services/account_service.dart';
import '../services/guest_service.dart';
import 'account_management_screen.dart';
import 'guest_upgrade_screen.dart';
import '../onboarding/payment_accounts_screen.dart';
import '../onboarding/slip_settings_screen.dart';
import '../utils/l10n.dart';
import '../widgets/skeleton_loader.dart';
import '../widgets/scramble_text.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _loadingSettings = true;
  static const _unspecified = '\u0e44\u0e21\u0e48\u0e23\u0e30\u0e1a\u0e38';
  Future<void> _settingsSaveQueue = Future<void>.value();
  List<String> _categories = [
    'อาหาร',
    'เดินทาง',
    'ช้อปปิ้ง',
    'บิล/ค่าใช้จ่าย',
    'เงินเดือน/รายรับ',
    'ความบันเทิง',
    'สุขภาพ/พยาบาล',
    'ที่อยู่อาศัย',
    'การศึกษา',
    'การลงทุน',
    'อื่นๆ'
  ];

  List<String> _payments = [];

  Map<String, int> _categoryIconCodes = {};
  Map<String, int> _paymentIconCodes = {};
  Map<String, int> _categoryColorValues = {};
  Map<String, int> _paymentColorValues = {};

  final List<Color> _availableColors = [
    Colors.orange,
    Colors.blue,
    Colors.purple,
    Colors.green,
    Colors.redAccent,
    Colors.teal,
    Colors.pink,
    Colors.amber,
    Colors.cyan,
    Colors.indigo,
    Colors.brown,
    Colors.blueGrey,
  ];

  final List<IconData> _selectableCategoryIcons = [
    Icons.restaurant,
    Icons.directions_car,
    Icons.shopping_bag,
    Icons.receipt,
    Icons.account_balance_wallet,
    Icons.movie,
    Icons.medical_services,
    Icons.home,
    Icons.school,
    Icons.trending_up,
    Icons.pets,
    Icons.fitness_center,
    Icons.flight,
    Icons.sports_esports,
    Icons.phone_android,
    Icons.build,
    Icons.card_giftcard,
    Icons.category,
  ];

  final List<IconData> _selectablePaymentIcons = [
    Icons.payments_outlined,
    Icons.account_balance_wallet_outlined,
    Icons.account_balance_wallet,
    Icons.wallet,
    Icons.credit_card,
    Icons.account_balance,
    Icons.qr_code_scanner,
    Icons.contactless,
    Icons.currency_exchange,
    Icons.monetization_on,
    Icons.card_membership,
    Icons.store,
  ];

  final CollectionReference _transactionsCollection =
      GuestService.activeDocument.collection('transactions');

  bool _isInTrash(QueryDocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return data['deletedAt'] is Timestamp;
  }

  Future<void> _purgeExpiredTrash() async {
    final cutoff = DateTime.now().subtract(const Duration(days: 30));
    final snap = await _transactionsCollection.get();
    final expired = snap.docs.where((d) {
      final value = d.data() as Map<String, dynamic>;
      final deletedAt = value['deletedAt'];
      return deletedAt is Timestamp && deletedAt.toDate().isBefore(cutoff);
    }).toList();
    for (var i = 0; i < expired.length; i += 400) {
      final batch = FirebaseFirestore.instance.batch();
      for (final doc in expired.skip(i).take(400)) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }
  }

  void _openTrash() {
    _purgeExpiredTrash();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(
            title: ScrambleText(T.get('trash')),
            actions: [
              IconButton(
                tooltip: T.get('emptyTrash'),
                icon: const Icon(Icons.delete_sweep_outlined),
                onPressed: () async {
                  final snapshot = await _transactionsCollection.get();
                  final trashDocs = snapshot.docs.where(_isInTrash).toList();
                  if (trashDocs.isEmpty || !context.mounted) return;
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (dialogContext) => AlertDialog(
                      icon: const Icon(Icons.delete_forever_outlined),
                      title: ScrambleText(T.get('emptyTrash')),
                      content: Text(
                        T
                            .get('emptyTrashConfirmContent')
                            .replaceAll('{count}', trashDocs.length.toString()),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(dialogContext, false),
                          child: ScrambleText(T.get('cancel')),
                        ),
                        FilledButton.icon(
                          onPressed: () => Navigator.pop(dialogContext, true),
                          icon: const Icon(Icons.delete_forever_outlined),
                          label: ScrambleText(T.get('emptyTrash')),
                        ),
                      ],
                    ),
                  );
                  if (confirmed != true) return;
                  for (var i = 0; i < trashDocs.length; i += 400) {
                    final batch = FirebaseFirestore.instance.batch();
                    for (final doc in trashDocs.skip(i).take(400)) {
                      batch.delete(doc.reference);
                    }
                    await batch.commit();
                  }
                },
              ),
            ],
          ),
          body: StreamBuilder<QuerySnapshot>(
            stream: _transactionsCollection.snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(child: ScrambleText(T.get('loadError')));
              }
              if (!snapshot.hasData) {
                return const SkeletonPulse(child: SkeletonList());
              }
              final docs = snapshot.data!.docs.where(_isInTrash).toList()
                ..sort((a, b) {
                  final aDeleted = (a.data()
                      as Map<String, dynamic>)['deletedAt'] as Timestamp;
                  final bDeleted = (b.data()
                      as Map<String, dynamic>)['deletedAt'] as Timestamp;
                  return bDeleted.compareTo(aDeleted);
                });
              if (docs.isEmpty) {
                return Center(child: ScrambleText(T.get('trashEmpty')));
              }

              return ListView.builder(
                itemCount: docs.length,
                itemBuilder: (context, index) {
                  final doc = docs[index];
                  final data = doc.data() as Map<String, dynamic>;
                  final amount = (data['amount'] as num?)?.toDouble() ?? 0;
                  final rawDate = data['date'];
                  final transactionDate = rawDate is Timestamp
                      ? rawDate.toDate().toLocal()
                      : DateTime.tryParse(rawDate?.toString() ?? '')?.toLocal();
                  final deletedAt =
                      (data['deletedAt'] as Timestamp).toDate().toLocal();
                  final isExpense =
                      data['isExpense'] == true || data['isExpense'] == 1;
                  final title = data['title']?.toString() ?? '';
                  final category = data['category']?.toString() ?? _unspecified;
                  final categoryColor = _getCategoryColor(category);
                  final categoryIcon = category == 'transfer'
                      ? Icons.swap_horiz
                      : _getCategoryIcon(category);
                  final payment =
                      data['paymentMethod']?.toString() ?? _unspecified;

                  return Card(
                    margin:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor:
                                categoryColor.withValues(alpha: .14),
                            child: Icon(
                              categoryIcon,
                              color: categoryColor,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                        child: Text(title,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w700),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis)),
                                    const SizedBox(width: 8),
                                    Text(
                                      '${isExpense ? '-' : '+'}${NumberFormat('#,##0.00').format(amount)} ฿',
                                      style: TextStyle(
                                          color: isExpense
                                              ? Colors.red
                                              : Colors.green,
                                          fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                Text(
                                    '${T.get(isExpense ? 'expense' : 'income')} · $category · $payment',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        Theme.of(context).textTheme.bodySmall),
                                if (transactionDate != null)
                                  Text(
                                      '${T.get('transactionDate')} ${DateFormat('dd/MM/yyyy HH:mm').format(transactionDate)}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall),
                                Text(
                                    '${T.get('deletedAt')} ${DateFormat('dd/MM/yyyy HH:mm').format(deletedAt)}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .error)),
                              ],
                            ),
                          ),
                          const SizedBox(width: 4),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                constraints: const BoxConstraints(),
                                padding: const EdgeInsets.all(8),
                                tooltip: T.get('restore'),
                                icon: const Icon(Icons.restore),
                                onPressed: () => doc.reference
                                    .update({'deletedAt': FieldValue.delete()}),
                              ),
                              IconButton(
                                constraints: const BoxConstraints(),
                                padding: const EdgeInsets.all(8),
                                tooltip: T.get('deletePermanently'),
                                icon: const Icon(Icons.delete_forever_outlined),
                                onPressed: () async {
                                  final confirmed = await showDialog<bool>(
                                    context: context,
                                    builder: (dialogContext) => AlertDialog(
                                      icon: const Icon(
                                        Icons.delete_forever_outlined,
                                      ),
                                      title: ScrambleText(
                                          T.get('deleteConfirmTitle')),
                                      content: Text(
                                        T
                                            .get('deleteNamedConfirmContent')
                                            .replaceAll(
                                              '{name}',
                                              (doc.data() as Map<String,
                                                      dynamic>)['title']
                                                  .toString(),
                                            ),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.pop(
                                              dialogContext, false),
                                          child: ScrambleText(T.get('cancel')),
                                        ),
                                        FilledButton.icon(
                                          onPressed: () => Navigator.pop(
                                              dialogContext, true),
                                          icon: const Icon(
                                            Icons.delete_forever_outlined,
                                          ),
                                          label: ScrambleText(
                                              T.get('deletePermanently')),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirmed == true) {
                                    await doc.reference.delete();
                                  }
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _updateTransactionsCategory(
      String oldCategory, String newCategory) async {
    final querySnapshot = await _transactionsCollection
        .where('category', isEqualTo: oldCategory)
        .get();

    if (querySnapshot.docs.isNotEmpty) {
      final batch = FirebaseFirestore.instance.batch();
      for (var doc in querySnapshot.docs) {
        batch.update(doc.reference, {'category': newCategory});
      }
      await batch.commit();
    }
  }

  Future<void> _updateTransactionsPayment(
      String oldPayment, String newPayment) async {
    final querySnapshot = await _transactionsCollection
        .where('paymentMethod', isEqualTo: oldPayment)
        .get();

    if (querySnapshot.docs.isNotEmpty) {
      final batch = FirebaseFirestore.instance.batch();
      for (var doc in querySnapshot.docs) {
        batch.update(doc.reference, {'paymentMethod': newPayment});
      }
      await batch.commit();
    }
  }

  @override
  void initState() {
    super.initState();
    _categories.insert(0, _unspecified);
    _payments.insert(0, _unspecified);
    _loadData();
  }

  IconData _getCategoryIcon(String cat) {
    if (_categoryIconCodes.containsKey(cat)) {
      final codePoint = _categoryIconCodes[cat];
      return _selectableCategoryIcons.firstWhere(
        (icon) => icon.codePoint == codePoint,
        orElse: () => Icons.category,
      );
    }
    switch (cat) {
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
      default:
        return Icons.category;
    }
  }

  Color _getCategoryColor(String cat) {
    if (_categoryColorValues.containsKey(cat)) {
      return Color(_categoryColorValues[cat]!);
    }
    switch (cat) {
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
      default:
        return Colors.blueGrey;
    }
  }

  IconData _getPaymentIcon(String pay) {
    if (_paymentIconCodes.containsKey(pay)) {
      final codePoint = _paymentIconCodes[pay];
      return _selectablePaymentIcons.firstWhere(
        (icon) => icon.codePoint == codePoint,
        orElse: () => Icons.payment,
      );
    }
    switch (pay) {
      case 'cash':
        return Icons.payments_outlined;
      case 'promptpay':
        return Icons.account_balance_wallet_outlined;
      case 'truemoney':
        return Icons.account_balance_wallet;
      case 'paotang':
        return Icons.wallet;
      default:
        return Icons.payment;
    }
  }

  Color _getPaymentColor(String pay) {
    if (_paymentColorValues.containsKey(pay)) {
      return Color(_paymentColorValues[pay]!);
    }
    switch (pay) {
      case 'cash':
        return Colors.green;
      case 'promptpay':
        return Colors.blue;
      case 'truemoney':
        return Colors.orange;
      case 'paotang':
        return Colors.lightBlue;
      default:
        return Colors.blueGrey;
    }
  }

  Future<void> _loadData() async {
    try {
      await _purgeExpiredTrash();
      final prefs = await SharedPreferences.getInstance();

      final customCats = prefs.getString(
          GuestService.workspacePreferenceKey('app_categories_list'));
      if (customCats != null) {
        final List<dynamic> decoded = jsonDecode(customCats);
        setState(() {
          _categories = decoded.map((e) => e.toString()).toList();
          if (!_categories.contains(_unspecified)) {
            _categories.insert(0, _unspecified);
          }
        });
      }

      final catIconsStr = prefs.getString(
          GuestService.workspacePreferenceKey('app_category_icon_codes'));
      if (catIconsStr != null) {
        final Map<String, dynamic> decoded = jsonDecode(catIconsStr);
        setState(() {
          _categoryIconCodes = decoded.map((k, v) => MapEntry(k, v as int));
        });
      }

      final catColorsStr = prefs.getString(
          GuestService.workspacePreferenceKey('app_category_color_values'));
      if (catColorsStr != null) {
        final Map<String, dynamic> decoded = jsonDecode(catColorsStr);
        setState(() {
          _categoryColorValues = decoded.map((k, v) => MapEntry(k, v as int));
        });
      }

      final customPayments = prefs
          .getString(GuestService.workspacePreferenceKey('app_payments_list'));
      if (customPayments != null) {
        final List<dynamic> decoded = jsonDecode(customPayments);
        setState(() {
          _payments = decoded.map((e) => e.toString()).toList();
          if (!_payments.contains(_unspecified)) {
            _payments.insert(0, _unspecified);
          }
        });
      }

      final payIconsStr = prefs.getString(
          GuestService.workspacePreferenceKey('app_payment_icon_codes'));
      if (payIconsStr != null) {
        final Map<String, dynamic> decoded = jsonDecode(payIconsStr);
        setState(() {
          _paymentIconCodes = decoded.map((k, v) => MapEntry(k, v as int));
        });
      }

      final payColorsStr = prefs.getString(
          GuestService.workspacePreferenceKey('app_payment_color_values'));
      if (payColorsStr != null) {
        final Map<String, dynamic> decoded = jsonDecode(payColorsStr);
        setState(() {
          _paymentColorValues = decoded.map((k, v) => MapEntry(k, v as int));
        });
      }
    } finally {
      if (mounted) setState(() => _loadingSettings = false);
    }
  }

  Future<void> _queueSettingsSave(Future<void> Function() save) {
    final pendingSave = _settingsSaveQueue.then((_) => save());
    _settingsSaveQueue = pendingSave.catchError((Object _) {});
    return pendingSave;
  }

  Future<void> _saveCategories() {
    final categories = jsonEncode(_categories.toList());
    final icons = jsonEncode(Map<String, int>.from(_categoryIconCodes));
    final colors = jsonEncode(Map<String, int>.from(_categoryColorValues));
    return _queueSettingsSave(() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          GuestService.workspacePreferenceKey('app_categories_list'),
          categories);
      await prefs.setString(
          GuestService.workspacePreferenceKey('app_category_icon_codes'),
          icons);
      await prefs.setString(
          GuestService.workspacePreferenceKey('app_category_color_values'),
          colors);
      await GuestService.saveCustomSettings();
    });
  }

  Future<void> _savePayments() {
    final payments = jsonEncode(_payments.toList());
    final icons = jsonEncode(Map<String, int>.from(_paymentIconCodes));
    final colors = jsonEncode(Map<String, int>.from(_paymentColorValues));
    return _queueSettingsSave(() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          GuestService.workspacePreferenceKey('app_payments_list'), payments);
      await prefs.setString(
          GuestService.workspacePreferenceKey('app_payment_icon_codes'), icons);
      await prefs.setString(
          GuestService.workspacePreferenceKey('app_payment_color_values'),
          colors);
      await GuestService.saveCustomSettings();
    });
  }

  void _showCategoryDialog(StateSetter setModalState, {String? oldCategory}) {
    final isEditing = oldCategory != null;
    final controller =
        TextEditingController(text: isEditing ? oldCategory : '');
    IconData selectedIcon = isEditing
        ? _getCategoryIcon(oldCategory)
        : _selectableCategoryIcons.first;
    Color selectedColor =
        isEditing ? _getCategoryColor(oldCategory) : _availableColors.first;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Text(isEditing ? T.get('editItem') : T.get('addCategory')),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: controller,
                    decoration: InputDecoration(
                      labelText: T.get('categoryName'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ScrambleText(T.get('selectIcon'),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _selectableCategoryIcons.map((icon) {
                      final isSelected =
                          selectedIcon.codePoint == icon.codePoint;
                      return GestureDetector(
                        onTap: () => setDialogState(() => selectedIcon = icon),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? Theme.of(context).colorScheme.primaryContainer
                                : Colors.transparent,
                            border: Border.all(
                                color: isSelected
                                    ? Theme.of(context).colorScheme.primary
                                    : Colors.grey.shade300),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(icon,
                              color: isSelected
                                  ? Theme.of(context).colorScheme.primary
                                  : Colors.grey),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  ScrambleText(T.get('pickColor'),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _availableColors.map((color) {
                      final isSelected =
                          selectedColor.toARGB32() == color.toARGB32();
                      return GestureDetector(
                        onTap: () =>
                            setDialogState(() => selectedColor = color),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            border: isSelected
                                ? Border.all(color: Colors.white, width: 3)
                                : null,
                            boxShadow: [
                              if (isSelected)
                                BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.3),
                                    blurRadius: 4,
                                    spreadRadius: 1)
                            ],
                          ),
                          child: isSelected
                              ? const Icon(Icons.check,
                                  color: Colors.white, size: 18)
                              : null,
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: ScrambleText(T.get('cancel'))),
              ElevatedButton(
                onPressed: () async {
                  final text = controller.text.trim();
                  if (text.isNotEmpty) {
                    setState(() {
                      if (isEditing) {
                        final index = _categories.indexOf(oldCategory);
                        if (index != -1) _categories[index] = text;
                        if (oldCategory != text) {
                          _categoryIconCodes.remove(oldCategory);
                          _categoryColorValues.remove(oldCategory);
                          _updateTransactionsCategory(oldCategory, text);
                        }
                      } else if (!_categories.contains(text)) {
                        _categories.add(text);
                      }
                      _categoryIconCodes[text] = selectedIcon.codePoint;
                      _categoryColorValues[text] = selectedColor.toARGB32();
                    });
                    await _saveCategories();
                    setModalState(() {});
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: ScrambleText(T.get('save')),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showPaymentDialog(StateSetter setModalState, {String? oldPayment}) {
    final isEditing = oldPayment != null;
    final initialPaymentLabel = isEditing ? oldPayment : '';
    final controller = TextEditingController(text: initialPaymentLabel);
    IconData selectedIcon =
        isEditing ? _getPaymentIcon(oldPayment) : _selectablePaymentIcons.first;
    Color selectedColor =
        isEditing ? _getPaymentColor(oldPayment) : _availableColors.first;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Text(isEditing ? T.get('editItem') : T.get('addPayment')),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: controller,
                    decoration: InputDecoration(
                      labelText: T.get('paymentName'),
                      hintText: T.get('accountNameHint'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ScrambleText(T.get('selectIcon'),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _selectablePaymentIcons.map((icon) {
                      final isSelected =
                          selectedIcon.codePoint == icon.codePoint;
                      return GestureDetector(
                        onTap: () => setDialogState(() => selectedIcon = icon),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? Theme.of(context)
                                    .colorScheme
                                    .secondaryContainer
                                : Colors.transparent,
                            border: Border.all(
                                color: isSelected
                                    ? Theme.of(context).colorScheme.secondary
                                    : Colors.grey.shade300),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(icon,
                              color: isSelected
                                  ? Theme.of(context).colorScheme.secondary
                                  : Colors.grey),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  ScrambleText(T.get('pickColor'),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _availableColors.map((color) {
                      final isSelected =
                          selectedColor.toARGB32() == color.toARGB32();
                      return GestureDetector(
                        onTap: () =>
                            setDialogState(() => selectedColor = color),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            border: isSelected
                                ? Border.all(color: Colors.white, width: 3)
                                : null,
                            boxShadow: [
                              if (isSelected)
                                BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.3),
                                    blurRadius: 4,
                                    spreadRadius: 1)
                            ],
                          ),
                          child: isSelected
                              ? const Icon(Icons.check,
                                  color: Colors.white, size: 18)
                              : null,
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: ScrambleText(T.get('cancel'))),
              ElevatedButton(
                onPressed: () async {
                  final inputText = controller.text.trim();
                  final text = inputText;
                  if (text.isNotEmpty) {
                    setState(() {
                      if (isEditing) {
                        final index = _payments.indexOf(oldPayment);
                        if (index != -1) _payments[index] = text;
                        if (oldPayment != text) {
                          _paymentIconCodes.remove(oldPayment);
                          _paymentColorValues.remove(oldPayment);
                          _updateTransactionsPayment(oldPayment, text);
                        }
                      } else if (!_payments.contains(text)) {
                        _payments.add(text);
                      }
                      _paymentIconCodes[text] = selectedIcon.codePoint;
                      _paymentColorValues[text] = selectedColor.toARGB32();
                    });
                    await _savePayments();
                    setModalState(() {});
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: ScrambleText(T.get('save')),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<bool?> _confirmDeleteCategory(String category) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: ScrambleText(T.get('deleteConfirmTitle')),
        content: ScrambleText(
            T.get('deleteNamedConfirmContent').replaceAll('{name}', category)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: ScrambleText(T.get('cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: ScrambleText(T.get('delete')),
          ),
        ],
      ),
    );
  }

  Future<bool?> _confirmDeletePayment(String payment) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: ScrambleText(T.get('deleteConfirmTitle')),
        content: ScrambleText(
            T.get('deleteNamedConfirmContent').replaceAll('{name}', payment)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: ScrambleText(T.get('cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: ScrambleText(T.get('delete')),
          ),
        ],
      ),
    );
  }

  void _openManageCategoriesScreen() {
    final selected = <String>{};
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => StatefulBuilder(
          builder: (context, setModalState) {
            return Scaffold(
              appBar: AppBar(
                title: ScrambleText(T.get('manageCategories')),
                actions: [
                  IconButton(
                    tooltip: T.get('addCategory'),
                    onPressed: () => _showCategoryDialog(setModalState),
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              body: ReorderableListView.builder(
                buildDefaultDragHandles: false,
                onReorderItem: (oldIndex, newIndex) async {
                  setState(() {
                    final category = _categories.removeAt(oldIndex);
                    _categories.insert(newIndex, category);
                  });
                  await _saveCategories();
                  setModalState(() {});
                },
                padding: EdgeInsets.only(
                  left: 16,
                  right: 16,
                  top: 16,
                  bottom: MediaQuery.of(context).padding.bottom + 16,
                ),
                itemCount: _categories.length,
                itemBuilder: (context, index) {
                  final cat = _categories[index];
                  final catColor = _getCategoryColor(cat);
                  return Dismissible(
                    key: ValueKey(cat),
                    direction: DismissDirection.endToStart,
                    confirmDismiss: (direction) async {
                      if (cat == _unspecified) return false;
                      return await _confirmDeleteCategory(cat);
                    },
                    onDismissed: (direction) async {
                      setState(() {
                        _categories.remove(cat);
                        _categoryIconCodes.remove(cat);
                        _categoryColorValues.remove(cat);
                      });
                      await _saveCategories();
                      await _updateTransactionsCategory(cat, _unspecified);
                      setModalState(() {});
                    },
                    background: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 20),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: Colors.red,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.delete, color: Colors.white),
                          const SizedBox(width: 8),
                          ScrambleText(T.get('delete'),
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                    child: Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      child: ListTile(
                        title: Text(cat,
                            style:
                                const TextStyle(fontWeight: FontWeight.bold)),
                        trailing: ReorderableDelayedDragStartListener(
                          index: index,
                          child: const Icon(Icons.drag_handle),
                        ),
                        leading: cat == _unspecified
                            ? const CircleAvatar(
                                child: Icon(Icons.lock_outline))
                            : selected.contains(cat)
                                ? const CircleAvatar(child: Icon(Icons.check))
                                : CircleAvatar(
                                    backgroundColor:
                                        catColor.withValues(alpha: 0.2),
                                    child: Icon(_getCategoryIcon(cat),
                                        color: catColor)),
                        onLongPress: cat == _unspecified
                            ? null
                            : () => setModalState(() => selected.add(cat)),
                        onTap: cat == _unspecified
                            ? null
                            : selected.isNotEmpty
                                ? () => setModalState(() =>
                                    selected.contains(cat)
                                        ? selected.remove(cat)
                                        : selected.add(cat))
                                : () => _showCategoryDialog(setModalState,
                                    oldCategory: cat),
                      ),
                    ),
                  );
                },
              ),
              bottomNavigationBar: selected.isEmpty
                  ? null
                  : SafeArea(
                      child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(children: [
                            Expanded(
                                child: Text(
                                    '${selected.length} ${T.get('selectedTransactions')}')),
                            TextButton(
                                onPressed: () => setModalState(selected.clear),
                                child: ScrambleText(T.get('cancel'))),
                            const SizedBox(width: 8),
                            FilledButton.icon(
                                onPressed: () async {
                                  final remove = selected.toList();
                                  for (final cat in remove) {
                                    await _updateTransactionsCategory(
                                        cat, _unspecified);
                                    _categories.remove(cat);
                                    _categoryIconCodes.remove(cat);
                                    _categoryColorValues.remove(cat);
                                  }
                                  selected.clear();
                                  await _saveCategories();
                                  setModalState(() {});
                                },
                                icon: const Icon(Icons.delete_outline),
                                label: ScrambleText(T.get('delete'))),
                          ])),
                    ),
            );
          },
        ),
      ),
    );
  }

  void _openManagePaymentsScreen() {
    final selected = <String>{};
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => StatefulBuilder(
          builder: (context, setModalState) {
            return Scaffold(
              appBar: AppBar(
                title: ScrambleText(T.get('managePayments')),
                actions: [
                  IconButton(
                    tooltip: T.get('addPayment'),
                    onPressed: () => _showPaymentDialog(setModalState),
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              body: ReorderableListView.builder(
                buildDefaultDragHandles: false,
                onReorderItem: (oldIndex, newIndex) async {
                  setState(() {
                    final payment = _payments.removeAt(oldIndex);
                    _payments.insert(newIndex, payment);
                  });
                  await _savePayments();
                  setModalState(() {});
                },
                padding: EdgeInsets.only(
                  left: 16,
                  right: 16,
                  top: 16,
                  bottom: MediaQuery.of(context).padding.bottom + 16,
                ),
                itemCount: _payments.length,
                itemBuilder: (context, index) {
                  final pay = _payments[index];
                  final payColor = _getPaymentColor(pay);
                  return Dismissible(
                    key: ValueKey(pay),
                    direction: DismissDirection.endToStart,
                    confirmDismiss: (direction) async {
                      if (pay == _unspecified) return false;
                      return await _confirmDeletePayment(pay);
                    },
                    onDismissed: (direction) async {
                      setState(() {
                        _payments.remove(pay);
                        _paymentIconCodes.remove(pay);
                        _paymentColorValues.remove(pay);
                      });
                      await _savePayments();
                      await _updateTransactionsPayment(pay, _unspecified);
                      setModalState(() {});
                    },
                    background: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 20),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: Colors.red,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.delete, color: Colors.white),
                          const SizedBox(width: 8),
                          ScrambleText(T.get('delete'),
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                    child: Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      child: ListTile(
                        title: Text(pay,
                            style:
                                const TextStyle(fontWeight: FontWeight.bold)),
                        trailing: ReorderableDelayedDragStartListener(
                          index: index,
                          child: const Icon(Icons.drag_handle),
                        ),
                        leading: pay == _unspecified
                            ? const CircleAvatar(
                                child: Icon(Icons.lock_outline))
                            : selected.contains(pay)
                                ? const CircleAvatar(child: Icon(Icons.check))
                                : CircleAvatar(
                                    backgroundColor:
                                        payColor.withValues(alpha: 0.2),
                                    child: Icon(_getPaymentIcon(pay),
                                        color: payColor)),
                        onLongPress: pay == _unspecified
                            ? null
                            : () => setModalState(() => selected.add(pay)),
                        onTap: pay == _unspecified
                            ? null
                            : selected.isNotEmpty
                                ? () => setModalState(() =>
                                    selected.contains(pay)
                                        ? selected.remove(pay)
                                        : selected.add(pay))
                                : () => _showPaymentDialog(setModalState,
                                    oldPayment: pay),
                      ),
                    ),
                  );
                },
              ),
              bottomNavigationBar: selected.isEmpty
                  ? null
                  : SafeArea(
                      child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(children: [
                            Expanded(
                                child: Text(
                                    '${selected.length} ${T.get('selectedTransactions')}')),
                            TextButton(
                                onPressed: () => setModalState(selected.clear),
                                child: ScrambleText(T.get('cancel'))),
                            const SizedBox(width: 8),
                            FilledButton.icon(
                                onPressed: () async {
                                  final remove = selected.toList();
                                  for (final pay in remove) {
                                    await _updateTransactionsPayment(
                                        pay, _unspecified);
                                    _payments.remove(pay);
                                    _paymentIconCodes.remove(pay);
                                    _paymentColorValues.remove(pay);
                                  }
                                  selected.clear();
                                  await _savePayments();
                                  setModalState(() {});
                                },
                                icon: const Icon(Icons.delete_outline),
                                label: ScrambleText(T.get('delete'))),
                          ])),
                    ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildSectionHeading(String key) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 10),
        child: ScrambleText(
          T.get(key),
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: languageNotifier,
      builder: (context, currentLang, child) {
        return Scaffold(
          appBar: AppBar(
            title: ScrambleText(T.get('settings')),
            centerTitle: false,
          ),
          body: _loadingSettings
              ? const SkeletonPulse(child: SkeletonList(itemCount: 6))
              : ListView(
                  padding: EdgeInsets.only(
                    left: 20,
                    right: 20,
                    top: 16,
                    bottom: MediaQuery.of(context).padding.bottom + 24,
                  ),
                  children: [
                    ScrambleText(
                      T.get('settingsIntro'),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                    _buildSectionHeading('account'),
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 8,
                        ),
                        leading: CircleAvatar(
                          backgroundColor: const Color(0xFF0A665E),
                          foregroundColor: Colors.white,
                          child: Icon(
                            AccountService.user == null
                                ? Icons.person_outline
                                : Icons.verified_user_outlined,
                          ),
                        ),
                        title: ScrambleText(T.get('accountManagement')),
                        subtitle: Text(
                          '${GuestService.workspaceName ?? GuestService.guestId} · '
                          '${AccountService.user?.email ?? T.get('guestMode')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const AccountManagementScreen(),
                          ),
                        ),
                      ),
                    ),
                    _buildSectionHeading('settingsDataTools'),
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          ListTile(
                            leading: const Icon(Icons.category_outlined),
                            title: ScrambleText(T.get('manageCategories')),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: _openManageCategoriesScreen,
                          ),
                          const Divider(height: 1, indent: 56),
                          ListTile(
                            leading: const Icon(Icons.payment_outlined),
                            title: ScrambleText(T.get('managePayments')),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: _openManagePaymentsScreen,
                          ),
                          const Divider(height: 1, indent: 56),
                          ListTile(
                            leading: const Icon(Icons.account_balance_outlined),
                            title: ScrambleText(T.get('obSettingsAccounts')),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                  builder: (_) =>
                                      const PaymentAccountsScreen()),
                            ),
                          ),
                          const Divider(height: 1, indent: 56),
                          ListTile(
                            leading:
                                const Icon(Icons.document_scanner_outlined),
                            title: ScrambleText(T.get('obSettingsSlips')),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                  builder: (_) => const SlipSettingsScreen()),
                            ),
                          ),
                          if (AccountService.user == null &&
                              GuestService.hasActiveGuest) ...[
                            const Divider(height: 1, indent: 56),
                            ListTile(
                              leading: const Icon(Icons.upgrade),
                              title: ScrambleText(T.get('obSettingsUpgrade')),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                    builder: (_) => const GuestUpgradeScreen()),
                              ),
                            ),
                          ],
                          const Divider(height: 1, indent: 56),
                          ListTile(
                            leading: const Icon(Icons.delete_outline),
                            title: ScrambleText(T.get('trash')),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: _openTrash,
                          ),
                        ],
                      ),
                    ),
                    _buildSectionHeading('settingsDisplay'),
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          ListTile(
                            leading: const Icon(Icons.palette_outlined),
                            title: ScrambleText(T.get('theme')),
                            trailing: ValueListenableBuilder<String>(
                              valueListenable: themeNotifier,
                              builder: (context, currentTheme, _) {
                                return DropdownButton<String>(
                                  value: currentTheme,
                                  underline: const SizedBox(),
                                  items: [
                                    DropdownMenuItem(
                                        value: 'light',
                                        child:
                                            ScrambleText(T.get('lightMode'))),
                                    DropdownMenuItem(
                                        value: 'dark',
                                        child: ScrambleText(T.get('darkMode'))),
                                  ],
                                  onChanged: (val) async {
                                    if (val != null) {
                                      themeNotifier.value = val;
                                      final prefs =
                                          await SharedPreferences.getInstance();
                                      await prefs.setString(
                                          'app_theme_mode', val);
                                    }
                                  },
                                );
                              },
                            ),
                          ),
                          const Divider(height: 1, indent: 56),
                          ListTile(
                            leading: const Icon(Icons.language),
                            title: ScrambleText(T.get('language')),
                            trailing: DropdownButton<String>(
                              value: currentLang,
                              underline: const SizedBox(),
                              items: [
                                DropdownMenuItem(
                                    value: 'th',
                                    child: ScrambleText(T.get('thaiLanguage'))),
                                DropdownMenuItem(
                                    value: 'en',
                                    child:
                                        ScrambleText(T.get('englishLanguage'))),
                              ],
                              onChanged: (val) {
                                if (val != null) languageNotifier.value = val;
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    _buildSectionHeading('about'),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              T
                                  .get('app_version')
                                  .replaceAll('{version}', appBuildName ?? '—'),
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const SizedBox(height: 8),
                            ScrambleText(
                              T.get('about_desc'),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }
}
