import '../widgets/pattern_background.dart';
import '../widgets/safe_sheet.dart';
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
import '../onboarding/payment_accounts_screen.dart';
import '../onboarding/slip_settings_screen.dart';
import '../utils/l10n.dart';
import 'smart_memory_screen.dart';
import '../widgets/skeleton_loader.dart';
import '../widgets/scramble_text.dart';
import '../widgets/sheet_widgets.dart';
import '../widgets/theme_transition.dart';
import '../utils/app_theme.dart';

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

  Map<String, int> _categoryIconCodes = {};
  Map<String, int> _categoryColorValues = {};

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
        builder: (context) => PatternBackground(
            pattern: BgPattern.circuit,
            child: Scaffold(
              backgroundColor: Colors.transparent,
              appBar: AppBar(
                title: ScrambleText(T.get('trash')),
                actions: [
                  IconButton(
                    tooltip: T.get('emptyTrash'),
                    icon: const Icon(Icons.delete_sweep_outlined),
                    onPressed: () async {
                      final snapshot = await _transactionsCollection.get();
                      final trashDocs =
                          snapshot.docs.where(_isInTrash).toList();
                      if (trashDocs.isEmpty || !context.mounted) return;
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (dialogContext) => AlertDialog(
                          icon: const Icon(Icons.delete_forever_outlined),
                          title: ScrambleText(T.get('emptyTrash')),
                          content: Text(
                            T.get('emptyTrashConfirmContent').replaceAll(
                                '{count}', trashDocs.length.toString()),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () =>
                                  Navigator.pop(dialogContext, false),
                              child: ScrambleText(T.get('cancel')),
                            ),
                            FilledButton.icon(
                              onPressed: () =>
                                  Navigator.pop(dialogContext, true),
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
                          : DateTime.tryParse(rawDate?.toString() ?? '')
                              ?.toLocal();
                      final deletedAt =
                          (data['deletedAt'] as Timestamp).toDate().toLocal();
                      final isExpense =
                          data['isExpense'] == true || data['isExpense'] == 1;
                      final title = data['title']?.toString() ?? '';
                      final category =
                          data['category']?.toString() ?? _unspecified;
                      final categoryColor = _getCategoryColor(category);
                      final categoryIcon = category == 'transfer'
                          ? Icons.swap_horiz
                          : _getCategoryIcon(category);
                      final payment =
                          data['paymentMethod']?.toString() ?? _unspecified;

                      return Card(
                        margin: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 5),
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
                                                    fontWeight:
                                                        FontWeight.w700),
                                                maxLines: 1,
                                                overflow:
                                                    TextOverflow.ellipsis)),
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
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall),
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
                                    onPressed: () => doc.reference.update(
                                        {'deletedAt': FieldValue.delete()}),
                                  ),
                                  IconButton(
                                    constraints: const BoxConstraints(),
                                    padding: const EdgeInsets.all(8),
                                    tooltip: T.get('deletePermanently'),
                                    icon: const Icon(
                                        Icons.delete_forever_outlined),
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
                                                .get(
                                                    'deleteNamedConfirmContent')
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
                                              child:
                                                  ScrambleText(T.get('cancel')),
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
            )),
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

  @override
  void initState() {
    super.initState();
    _categories.insert(0, _unspecified);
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

  void _openManageCategoriesScreen() {
    final selected = <String>{};
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => StatefulBuilder(
          builder: (context, setModalState) {
            return PatternBackground(
                pattern: BgPattern.circuit,
                child: Scaffold(
                  backgroundColor: Colors.transparent,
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
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold)),
                            trailing: ReorderableDelayedDragStartListener(
                              index: index,
                              child: const Icon(Icons.drag_handle),
                            ),
                            leading: cat == _unspecified
                                ? const CircleAvatar(
                                    child: Icon(Icons.lock_outline))
                                : selected.contains(cat)
                                    ? const CircleAvatar(
                                        child: Icon(Icons.check))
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
                                    onPressed: () =>
                                        setModalState(selected.clear),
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
                ));
          },
        ),
      ),
    );
  }

  Widget _oneLine(String text) =>
      Text(text, maxLines: 1, overflow: TextOverflow.ellipsis);

  Future<void> _chooseTheme() => showSafeSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (sheetContext) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: ValueListenableBuilder<String>(
              valueListenable: themeNotifier,
              builder: (context, mode, _) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SheetHeader(
                    icon: Icons.palette_outlined,
                    title: T.get('theme'),
                    subtitle: T.get('chooseTheme'),
                  ),
                  Row(children: [
                    for (final key in const ['light', 'dark']) ...[
                      Expanded(
                        child: _ThemeModeTile(
                          dark: key == 'dark',
                          label:
                              T.get(key == 'dark' ? 'darkMode' : 'lightMode'),
                          selected: mode == key,
                          onTap: () {
                            if (mode == key) return;
                            ThemeTransition.run(
                                sheetContext, () => themeNotifier.value = key);
                          },
                        ),
                      ),
                      if (key == 'light') const SizedBox(width: 12),
                    ],
                  ]),
                  const SizedBox(height: 20),
                  Text(T.get('appColor'),
                      style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 10),
                  ValueListenableBuilder<int>(
                    valueListenable: accentNotifier,
                    builder: (context, accent, _) => Wrap(
                      spacing: 14,
                      runSpacing: 14,
                      children: [
                        for (var i = 0; i < AppThemes.accents.length; i++)
                          Semantics(
                            button: true,
                            selected: accent == i,
                            label: T.get('accent$i'),
                            child: GestureDetector(
                              onTap: () => accentNotifier.value = i,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: AppThemes.accents[i],
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: accent == i
                                        ? Theme.of(context)
                                            .colorScheme
                                            .onSurface
                                        : Colors.transparent,
                                    width: 3,
                                  ),
                                ),
                                child: accent == i
                                    ? const Icon(Icons.check_rounded,
                                        color: Colors.white)
                                    : null,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  Future<void> _chooseLanguage() => showSafeSheet<void>(
        context: context,
        builder: (sheetContext) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: ValueListenableBuilder<String>(
              valueListenable: languageNotifier,
              builder: (context, lang, _) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SheetHeader(
                    icon: Icons.language,
                    title: T.get('language'),
                    subtitle: T.get('chooseLanguage'),
                  ),
                  for (final code in const ['th', 'en'])
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        child: Text(code.toUpperCase(),
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w800)),
                      ),
                      title: Text(T.get(
                          code == 'th' ? 'thaiLanguage' : 'englishLanguage')),
                      trailing: lang == code
                          ? Icon(Icons.check_circle_rounded,
                              color: Theme.of(context).colorScheme.primary)
                          : null,
                      onTap: () {
                        languageNotifier.value = code;
                        Navigator.pop(sheetContext);
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      );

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
        return PatternBackground(
            pattern: BgPattern.circuit,
            child: Scaffold(
              backgroundColor: Colors.transparent,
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
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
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
                            subtitle: _oneLine(
                                '${GuestService.workspaceName ?? GuestService.guestId} · '
                                '${AccountService.user?.email ?? T.get('guestMode')}'),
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
                                subtitle: _oneLine(T.get('setDescCategories')),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: _openManageCategoriesScreen,
                              ),
                              const Divider(height: 1, indent: 56),
                              ListTile(
                                leading:
                                    const Icon(Icons.account_balance_outlined),
                                title: ScrambleText(T.get('managePayments')),
                                subtitle: _oneLine(T.get('setDescAccounts')),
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
                                subtitle: _oneLine(T.get('setDescSlips')),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) =>
                                          const SlipSettingsScreen()),
                                ),
                              ),
                              const Divider(height: 1, indent: 56),
                              ListTile(
                                leading: const Icon(Icons.psychology_outlined),
                                title: ScrambleText(T.get('smartMemory')),
                                subtitle: _oneLine(T.get('setDescSmartMemory')),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) =>
                                          const SmartMemoryScreen()),
                                ),
                              ),
                              const Divider(height: 1, indent: 56),
                              ListTile(
                                leading: const Icon(Icons.delete_outline),
                                title: ScrambleText(T.get('trash')),
                                subtitle: _oneLine(T.get('setDescTrash')),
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
                                subtitle: ValueListenableBuilder<String>(
                                  valueListenable: themeNotifier,
                                  builder: (context, mode, _) =>
                                      ValueListenableBuilder<int>(
                                    valueListenable: accentNotifier,
                                    builder: (context, accent, _) => _oneLine(
                                        '${T.get(mode == 'dark' ? 'darkMode' : 'lightMode')} · ${T.get('accent$accent')}'),
                                  ),
                                ),
                                trailing: ValueListenableBuilder<int>(
                                  valueListenable: accentNotifier,
                                  builder: (context, accent, _) => CircleAvatar(
                                    radius: 11,
                                    backgroundColor: AppThemes.accents[accent],
                                  ),
                                ),
                                onTap: _chooseTheme,
                              ),
                              const Divider(height: 1, indent: 56),
                              ListTile(
                                leading: const Icon(Icons.language),
                                title: ScrambleText(T.get('language')),
                                subtitle: _oneLine(T.get(currentLang == 'th'
                                    ? 'thaiLanguage'
                                    : 'englishLanguage')),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: _chooseLanguage,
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
                                  T.get('app_version').replaceAll(
                                      '{version}', appBuildName ?? '—'),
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
            ));
      },
    );
  }
}

class _ThemeModeTile extends StatelessWidget {
  const _ThemeModeTile({
    required this.dark,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final bool dark;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = dark ? const Color(0xFF1C1C1E) : const Color(0xFFF2F2F7);
    final card = dark ? const Color(0xFF2C2C2E) : Colors.white;
    final ink = dark ? Colors.white : Colors.black87;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? scheme.primary : scheme.outlineVariant,
              width: selected ? 2.5 : 1,
            ),
          ),
          child: Column(children: [
            Container(
              height: 64,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                      width: 34,
                      height: 6,
                      decoration: BoxDecoration(
                          color: ink.withValues(alpha: .7),
                          borderRadius: BorderRadius.circular(3))),
                  const SizedBox(height: 6),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                          color: card, borderRadius: BorderRadius.circular(6)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(dark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                  size: 16, color: selected ? scheme.primary : null),
              const SizedBox(width: 6),
              Text(label,
                  style: TextStyle(
                      fontWeight:
                          selected ? FontWeight.w800 : FontWeight.w600)),
            ]),
          ]),
        ),
      ),
    );
  }
}
