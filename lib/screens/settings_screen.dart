import '../utils/legacy_icons.dart';
import '../widgets/pattern_background.dart';
import '../widgets/safe_sheet.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import '../widgets/state_message.dart';
import '../widgets/content_width.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

import '../main.dart';
import '../services/account_service.dart';
import '../services/guest_service.dart';
import 'about_screen.dart';
import 'privacy_screen.dart';
import '../services/data_export_service.dart';
import '../services/home_widget_service.dart';
import '../services/noah_sync_service.dart';
import '../services/slips/slip_reader_service.dart';
import 'account_management_screen.dart';
import '../widgets/app_logo.dart';
import 'payment_accounts_screen.dart';
import 'slip_settings_screen.dart';
import '../utils/l10n.dart';
import '../utils/readable.dart';
import '../utils/shown_name.dart';
import 'smart_memory_screen.dart';
import '../widgets/coach_tour.dart';
import '../widgets/page_hint.dart';
import '../widgets/skeleton_loader.dart';
import '../widgets/scramble_text.dart';
import '../widgets/sheet_widgets.dart';
import '../widgets/theme_mode_tile.dart';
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
    Icons.restaurant_rounded,
    Icons.directions_car_rounded,
    Icons.shopping_bag_rounded,
    Icons.receipt_rounded,
    Icons.account_balance_wallet_rounded,
    Icons.movie_rounded,
    Icons.medical_services_rounded,
    Icons.home_rounded,
    Icons.school_rounded,
    Icons.trending_up_rounded,
    Icons.pets_rounded,
    Icons.fitness_center_rounded,
    Icons.flight_rounded,
    Icons.sports_esports_rounded,
    Icons.phone_android_rounded,
    Icons.build_rounded,
    Icons.card_giftcard_rounded,
    Icons.category_rounded,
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
                    icon: const Icon(Icons.delete_sweep_rounded),
                    onPressed: () async {
                      final snapshot = await _transactionsCollection.get();
                      final trashDocs =
                          snapshot.docs.where(_isInTrash).toList();
                      if (trashDocs.isEmpty || !context.mounted) return;
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (dialogContext) => AlertDialog(
                          icon: const Icon(Icons.delete_forever_rounded),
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
                              icon: const Icon(Icons.delete_forever_rounded),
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
              body: ContentWidth(
                  child: StreamBuilder<QuerySnapshot>(
                stream: _transactionsCollection.snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                        child: StateMessage(
                            kind: StateKind.error,
                            title: T.get('loadError'),
                            message: T.get('loadErrorHint')));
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
                    return Center(
                        child: StateMessage(
                            kind: StateKind.empty,
                            icon: Icons.delete_outline_rounded,
                            title: T.get('trashEmpty'),
                            message: T.get('trashEmptyHint')));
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
                          ? Icons.swap_horiz_rounded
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
                                          '${isExpense ? '-' : '+'}฿${NumberFormat('#,##0.00').format(amount)}',
                                          style: TextStyle(
                                              color: isExpense
                                                  ? Readable.expense(
                                                      Theme.of(context)
                                                          .brightness)
                                                  : Readable.income(
                                                      Theme.of(context)
                                                          .brightness),
                                              fontWeight: FontWeight.bold),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                        '${T.get(isExpense ? 'expense' : 'income')} · ${category == 'transfer' ? T.get('transfer') : shownName(category)} · ${shownName(payment)}',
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
                                    icon: const Icon(Icons.restore_rounded),
                                    onPressed: () => doc.reference.update(
                                        {'deletedAt': FieldValue.delete()}),
                                  ),
                                  IconButton(
                                    constraints: const BoxConstraints(),
                                    padding: const EdgeInsets.all(8),
                                    tooltip: T.get('deletePermanently'),
                                    icon: const Icon(
                                        Icons.delete_forever_rounded),
                                    onPressed: () async {
                                      final confirmed = await showDialog<bool>(
                                        context: context,
                                        builder: (dialogContext) => AlertDialog(
                                          icon: const Icon(
                                            Icons.delete_forever_rounded,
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
                                                Icons.delete_forever_rounded,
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
              )),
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
        (icon) => icon.codePoint == LegacyIcons.upgrade(codePoint ?? 0),
        orElse: () => Icons.category_rounded,
      );
    }
    switch (cat) {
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
      default:
        return Icons.category_rounded;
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

  /// Removes [cats] and moves their entries to "unspecified".
  Future<void> _deleteCategories(List<String> cats) async {
    setState(() {
      for (final cat in cats) {
        _categories.remove(cat);
        _categoryIconCodes.remove(cat);
        _categoryColorValues.remove(cat);
      }
    });
    await _saveCategories();
    for (final cat in cats) {
      await _updateTransactionsCategory(cat, _unspecified);
    }
  }

  /// The add / edit sheet: a live preview on top, then the name, the icon
  /// and the colour; one big save button at the bottom.
  void _showCategoryDialog(StateSetter setModalState, {String? oldCategory}) {
    final isEditing = oldCategory != null;
    final controller =
        TextEditingController(text: isEditing ? oldCategory : '');
    IconData selectedIcon = isEditing
        ? _getCategoryIcon(oldCategory)
        : _selectableCategoryIcons.first;
    Color selectedColor =
        isEditing ? _getCategoryColor(oldCategory) : _availableColors.first;
    String? error;

    showSafeSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          final scheme = Theme.of(context).colorScheme;
          final name = controller.text.trim();

          Future<void> save() async {
            final text = controller.text.trim();
            if (text.isEmpty) return;
            final clash = text != oldCategory && _categories.contains(text);
            if (clash) {
              setDialogState(() => error = T.get('categoryExists'));
              return;
            }
            setState(() {
              if (isEditing) {
                final index = _categories.indexOf(oldCategory);
                if (index != -1) _categories[index] = text;
                if (oldCategory != text) {
                  _categoryIconCodes.remove(oldCategory);
                  _categoryColorValues.remove(oldCategory);
                  _updateTransactionsCategory(oldCategory, text);
                }
              } else {
                _categories.add(text);
              }
              _categoryIconCodes[text] = selectedIcon.codePoint;
              _categoryColorValues[text] = selectedColor.toARGB32();
            });
            await _saveCategories();
            setModalState(() {});
            if (ctx.mounted) Navigator.pop(ctx);
          }

          Widget label(String text) => Padding(
                padding: const EdgeInsets.only(top: 18, bottom: 10),
                child: Text(text,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 14)),
              );

          return Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom),
            child: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(isEditing ? T.get('editItem') : T.get('addCategory'),
                        style: const TextStyle(
                            fontSize: 22, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 14),
                    // Live preview: how the category looks in the list.
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: selectedColor.withValues(alpha: .12),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color: selectedColor.withValues(alpha: .35)),
                      ),
                      child: Row(children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: selectedColor,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child:
                              Icon(selectedIcon, color: Colors.white, size: 28),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            name.isEmpty ? T.get('categoryName') : name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: name.isEmpty
                                  ? scheme.onSurfaceVariant
                                  : scheme.onSurface,
                            ),
                          ),
                        ),
                      ]),
                    ),
                    label(T.get('categoryName')),
                    TextField(
                      controller: controller,
                      autofocus: !isEditing,
                      textInputAction: TextInputAction.done,
                      style: const TextStyle(fontSize: 17),
                      onChanged: (_) => setDialogState(() => error = null),
                      onSubmitted: (_) => save(),
                      decoration: InputDecoration(
                        hintText: T.get('categoryNameHint'),
                        errorText: error,
                        prefixIcon: const Icon(Icons.edit_rounded),
                      ),
                    ),
                    label(T.get('selectIcon')),
                    GridView.count(
                      crossAxisCount: 6,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      children: [
                        for (final icon in _selectableCategoryIcons)
                          Builder(builder: (context) {
                            final on = selectedIcon.codePoint == icon.codePoint;
                            return Material(
                              color: on
                                  ? selectedColor
                                  : scheme.surfaceContainerHighest
                                      .withValues(alpha: .6),
                              borderRadius: BorderRadius.circular(14),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () =>
                                    setDialogState(() => selectedIcon = icon),
                                child: Icon(icon,
                                    color: on
                                        ? Colors.white
                                        : scheme.onSurfaceVariant),
                              ),
                            );
                          }),
                      ],
                    ),
                    label(T.get('pickColor')),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final color in _availableColors)
                          GestureDetector(
                            onTap: () =>
                                setDialogState(() => selectedColor = color),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: selectedColor.toARGB32() ==
                                          color.toARGB32()
                                      ? scheme.onSurface
                                      : Colors.transparent,
                                  width: 3,
                                ),
                              ),
                              child:
                                  selectedColor.toARGB32() == color.toARGB32()
                                      ? const Icon(Icons.check_rounded,
                                          color: Colors.white, size: 20)
                                      : null,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      height: 54,
                      child: FilledButton.icon(
                        onPressed: name.isEmpty ? null : save,
                        icon: const Icon(Icons.check_rounded),
                        label: Text(T.get('save'),
                            style: const TextStyle(fontSize: 16)),
                      ),
                    ),
                    if (isEditing && oldCategory != _unspecified) ...[
                      const SizedBox(height: 8),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                            foregroundColor: scheme.error,
                            minimumSize: const Size.fromHeight(48)),
                        onPressed: () async {
                          final ok = await _confirmDeleteCategory(oldCategory);
                          if (ok != true) return;
                          await _deleteCategories([oldCategory]);
                          setModalState(() {});
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                        icon: const Icon(Icons.delete_outline_rounded),
                        label: Text(T.get('deleteCategory')),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<bool?> _confirmDeleteCategory(String category) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.delete_outline_rounded),
        title: ScrambleText(T.get('deleteConfirmTitle')),
        content: Text(
            '${T.get('deleteNamedConfirmContent').replaceAll('{name}', category)}\n${T.get('categoryDeletedNote')}'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: ScrambleText(T.get('cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: Theme.of(ctx).colorScheme.error,
                foregroundColor: Theme.of(ctx).colorScheme.onError),
            onPressed: () => Navigator.pop(ctx, true),
            child: ScrambleText(T.get('delete')),
          ),
        ],
      ),
    );
  }

  /// Manage categories: a search box and a count on top, one card per
  /// category (tap to edit, swipe left to delete, drag the handle to
  /// reorder, long-press to pick several) and a big "add" button.
  void _openManageCategoriesScreen() {
    final selected = <String>{};
    final search = TextEditingController();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => StatefulBuilder(
          builder: (context, setModalState) {
            final scheme = Theme.of(context).colorScheme;
            final query = search.text.trim().toLowerCase();
            final searching = query.isNotEmpty;
            final visible = [
              for (final (i, cat) in _categories.indexed)
                if (!searching || cat.toLowerCase().contains(query)) (i, cat)
            ];

            Widget tile(int index, String cat) {
              final color = _getCategoryColor(cat);
              final locked = cat == _unspecified;
              final isPicked = selected.contains(cat);
              return Card(
                key: ValueKey(cat),
                margin: const EdgeInsets.only(bottom: 10),
                color: isPicked ? scheme.primaryContainer : null,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: isPicked
                      ? BorderSide(color: scheme.primary, width: 1.5)
                      : BorderSide.none,
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onLongPress: locked
                      ? null
                      : () => setModalState(() => selected.add(cat)),
                  onTap: locked
                      ? null
                      : selected.isNotEmpty
                          ? () => setModalState(() => isPicked
                              ? selected.remove(cat)
                              : selected.add(cat))
                          : () => _showCategoryDialog(setModalState,
                              oldCategory: cat),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                    child: Row(children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: isPicked
                              ? scheme.primary
                              : color.withValues(alpha: .15),
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: Icon(
                          isPicked
                              ? Icons.check_rounded
                              : locked
                                  ? Icons.lock_outline_rounded
                                  : _getCategoryIcon(cat),
                          color: isPicked ? scheme.onPrimary : color,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(shownName(cat),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                      if (!locked && selected.isEmpty)
                        Icon(Icons.chevron_right_rounded,
                            color:
                                scheme.onSurfaceVariant.withValues(alpha: .6)),
                      if (!searching)
                        ReorderableDragStartListener(
                          index: index,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 12),
                            child: Icon(Icons.drag_indicator_rounded,
                                color: scheme.onSurfaceVariant),
                          ),
                        )
                      else
                        const SizedBox(width: 12),
                    ]),
                  ),
                ),
              );
            }

            Widget swipeable(int index, String cat) => Dismissible(
                  key: ValueKey('d-$cat'),
                  direction: cat == _unspecified
                      ? DismissDirection.none
                      : DismissDirection.endToStart,
                  confirmDismiss: (_) => _confirmDeleteCategory(cat),
                  onDismissed: (_) async {
                    await _deleteCategories([cat]);
                    setModalState(() {});
                  },
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 22),
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: scheme.error,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.delete_rounded, color: scheme.onError),
                      const SizedBox(width: 8),
                      Text(T.get('delete'),
                          style: TextStyle(
                              color: scheme.onError,
                              fontWeight: FontWeight.bold)),
                    ]),
                  ),
                  child: tile(index, cat),
                );

            final header = Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PageHint(T.get('manageCategoriesHint')),
                  TextField(
                    controller: search,
                    onChanged: (_) => setModalState(() {}),
                    decoration: InputDecoration(
                      hintText: T.get('searchCategory'),
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: searching
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () {
                                search.clear();
                                setModalState(() {});
                              },
                            )
                          : null,
                    ),
                  ),
                  SectionTitle(
                    T.get('manageCategories'),
                    padding: const EdgeInsets.fromLTRB(2, 14, 2, 2),
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: .12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        T.count('categoriesCount', _categories.length),
                        style: TextStyle(
                            color: scheme.primary,
                            fontWeight: FontWeight.w700,
                            fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
            );

            final bottomPad = MediaQuery.of(context).padding.bottom + 96;
            return PatternBackground(
                pattern: BgPattern.circuit,
                child: Scaffold(
                  backgroundColor: Colors.transparent,
                  appBar: AppBar(
                    title: ScrambleText(T.get('manageCategories')),
                  ),
                  body: ContentWidth(
                      child: Column(children: [
                    header,
                    Expanded(
                      child: visible.isEmpty
                          ? Center(
                              child: Text(T.get('noCategoryMatch'),
                                  style: TextStyle(
                                      color: scheme.onSurfaceVariant)))
                          : searching
                              ? ListView(
                                  padding:
                                      EdgeInsets.fromLTRB(16, 8, 16, bottomPad),
                                  children: [
                                    for (final (i, cat) in visible)
                                      swipeable(i, cat)
                                  ],
                                )
                              : ReorderableListView.builder(
                                  buildDefaultDragHandles: false,
                                  proxyDecorator: (child, _, __) => Material(
                                      color: Colors.transparent,
                                      elevation: 6,
                                      borderRadius: BorderRadius.circular(18),
                                      child: child),
                                  onReorderItem: (oldIndex, newIndex) async {
                                    setState(() {
                                      final category =
                                          _categories.removeAt(oldIndex);
                                      _categories.insert(newIndex, category);
                                    });
                                    setModalState(() {});
                                    await _saveCategories();
                                  },
                                  padding:
                                      EdgeInsets.fromLTRB(16, 8, 16, bottomPad),
                                  itemCount: _categories.length,
                                  itemBuilder: (context, index) => KeyedSubtree(
                                    key: ValueKey('k-${_categories[index]}'),
                                    child: swipeable(index, _categories[index]),
                                  ),
                                ),
                    ),
                  ])),
                  floatingActionButtonLocation:
                      FloatingActionButtonLocation.centerFloat,
                  floatingActionButton: selected.isNotEmpty
                      ? null
                      : FloatingActionButton.extended(
                          onPressed: () => _showCategoryDialog(setModalState),
                          icon: const Icon(Icons.add_rounded),
                          label: Text(T.get('addCategory'),
                              style: const TextStyle(fontSize: 16)),
                        ),
                  bottomNavigationBar: selected.isEmpty
                      ? null
                      : SafeArea(
                          child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Row(children: [
                                Expanded(
                                    child: Text(
                                        '${selected.length} ${T.get('selectedTransactions')}',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700))),
                                TextButton(
                                    onPressed: () =>
                                        setModalState(selected.clear),
                                    child: ScrambleText(T.get('cancel'))),
                                const SizedBox(width: 8),
                                FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                        backgroundColor: scheme.error,
                                        foregroundColor: scheme.onError),
                                    onPressed: () async {
                                      final remove = selected.toList();
                                      selected.clear();
                                      await _deleteCategories(remove);
                                      setModalState(() {});
                                    },
                                    icon: const Icon(
                                        Icons.delete_outline_rounded),
                                    label: ScrambleText(T.get('delete'))),
                              ])),
                        ),
                ));
          },
        ),
      ),
    );
  }

  Widget _oneLine(String text) => Text(text,
      maxLines: Readable.largeText(context) ? 4 : 1,
      overflow: TextOverflow.ellipsis);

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
                    icon: Icons.palette_rounded,
                    title: T.get('theme'),
                    subtitle: T.get('chooseTheme'),
                  ),
                  Row(children: [
                    for (final key in const ['light', 'dark']) ...[
                      Expanded(
                        child: ThemeModeTile(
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
        showDragHandle: true,
        builder: (sheetContext) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: ValueListenableBuilder<String>(
              valueListenable: languageNotifier,
              builder: (context, lang, _) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SheetHeader(
                    icon: Icons.language_rounded,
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

  /// Leading icon in a soft tinted rounded square.
  Widget _lead(IconData icon) {
    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: primary.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, size: 22, color: primary),
    );
  }

  // ---- tour ------------------------------------------------------------

  final _tourAccountKey = GlobalKey();
  final _tourDataKey = GlobalKey();
  final _tourDisplayKey = GlobalKey();
  final _tourHelpKey = GlobalKey();
  bool _exporting = false;

  /// "Download my data": pick CSV or JSON, then Android asks where to save.
  Future<void> _exportData() async {
    if (_exporting) return;
    final messenger = ScaffoldMessenger.of(context);
    final format = await showDialog<ExportFormat>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Text(T.get('exportChoose')),
        children: [
          for (final (f, icon, title, desc) in [
            (
              ExportFormat.csv,
              Icons.table_chart_rounded,
              'exportPickCsv',
              'exportPickCsvDesc'
            ),
            (
              ExportFormat.json,
              Icons.data_object_rounded,
              'exportPickJson',
              'exportPickJsonDesc'
            ),
          ])
            ListTile(
              key: ValueKey('export-${f.name}'),
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: Icon(icon),
              title: Text(T.get(title),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(T.get(desc)),
              onTap: () => Navigator.pop(dialogContext, f),
            ),
        ],
      ),
    );
    if (format == null || !mounted) return;
    setState(() => _exporting = true);
    messenger.showSnackBar(SnackBar(
        content: Text(T.get('exportWorking')),
        duration: const Duration(seconds: 2)));
    final result = await DataExport.run(format);
    if (!mounted) return;
    setState(() => _exporting = false);
    messenger.hideCurrentSnackBar();
    if (result == ExportResult.cancelled) return;
    messenger.showSnackBar(SnackBar(
        content: Text(T.get(
            result == ExportResult.saved ? 'exportSaved' : 'exportFailed'))));
  }

  bool _tourQueued = false;

  /// Settings shows its short tour once, after the page has loaded.
  void _queueTour() {
    if (_tourQueued) return;
    _tourQueued = true;
    Future.delayed(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      CoachTour.maybeShow(context, id: 'settings', scroll: true, steps: [
        CoachStep(
            target: _tourAccountKey,
            icon: Icons.verified_user_rounded,
            title: T.get('tourSetAccountTitle'),
            text: T.get('tourSetAccount')),
        CoachStep(
            target: _tourDataKey,
            icon: Icons.category_rounded,
            title: T.get('tourSetDataTitle'),
            text: T.get('tourSetData')),
        CoachStep(
            target: _tourDisplayKey,
            icon: Icons.palette_rounded,
            title: T.get('tourSetDisplayTitle'),
            text: T.get('tourSetDisplay')),
        CoachStep(
            target: _tourHelpKey,
            icon: Icons.school_rounded,
            title: T.get('tourSetHelpTitle'),
            text: T.get('tourSetHelp')),
      ]);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_loadingSettings) _queueTour();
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
              body: ContentWidth(
                  child: _loadingSettings
                      ? const SkeletonPulse(child: SkeletonList(itemCount: 6))
                      : ListView(
                          // Build the whole (short) page up front: the tour
                          // scrolls to stops further down, and a stop that
                          // was never built would be skipped (Help was, once
                          // the widget section pushed it down).
                          scrollCacheExtent:
                              const ScrollCacheExtent.pixels(4000),
                          padding: EdgeInsets.only(
                            left: 20,
                            right: 20,
                            top: 16,
                            bottom: MediaQuery.of(context).padding.bottom + 24,
                          ),
                          children: [
                            // The page's one hint, right under its title.
                            PageHint(T.get('settingsHint')),
                            _buildSectionHeading('account'),
                            Card(
                              key: _tourAccountKey,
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
                                        ? Icons.person_outline_rounded
                                        : Icons.verified_user_rounded,
                                  ),
                                ),
                                title: ScrambleText(T.get('accountManagement')),
                                subtitle: _oneLine(
                                    '${GuestService.workspaceName ?? GuestService.guestId} · '
                                    '${AccountService.user?.email ?? T.get('guestMode')}'),
                                trailing:
                                    const Icon(Icons.chevron_right_rounded),
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        const AccountManagementScreen(),
                                  ),
                                ),
                              ),
                            ),
                            _buildSectionHeading('settingsDataTools'),
                            Card(
                              key: _tourDataKey,
                              clipBehavior: Clip.antiAlias,
                              child: Column(
                                children: [
                                  ListTile(
                                    leading: _lead(Icons.category_rounded),
                                    title:
                                        ScrambleText(T.get('manageCategories')),
                                    trailing:
                                        const Icon(Icons.chevron_right_rounded),
                                    onTap: _openManageCategoriesScreen,
                                  ),
                                  const Divider(height: 1, indent: 72),
                                  ListTile(
                                    leading:
                                        _lead(Icons.account_balance_rounded),
                                    title:
                                        ScrambleText(T.get('managePayments')),
                                    trailing:
                                        const Icon(Icons.chevron_right_rounded),
                                    onTap: () => Navigator.of(context).push(
                                      MaterialPageRoute(
                                          builder: (_) =>
                                              const PaymentAccountsScreen()),
                                    ),
                                  ),
                                  const Divider(height: 1, indent: 72),
                                  if (SlipReaderService.supported) ...[
                                    ListTile(
                                      leading:
                                          _lead(Icons.document_scanner_rounded),
                                      title: ScrambleText(
                                          T.get('obSettingsSlips')),
                                      trailing: const Icon(
                                          Icons.chevron_right_rounded),
                                      onTap: () => Navigator.of(context).push(
                                        MaterialPageRoute(
                                            builder: (_) =>
                                                const SlipSettingsScreen()),
                                      ),
                                    ),
                                    const Divider(height: 1, indent: 72),
                                  ],
                                  ListTile(
                                    leading: _lead(Icons.psychology_rounded),
                                    title: ScrambleText(T.get('smartMemory')),
                                    trailing:
                                        const Icon(Icons.chevron_right_rounded),
                                    onTap: () => Navigator.of(context).push(
                                      MaterialPageRoute(
                                          builder: (_) =>
                                              const SmartMemoryScreen()),
                                    ),
                                  ),
                                  const Divider(height: 1, indent: 72),
                                  ListTile(
                                    leading:
                                        _lead(Icons.delete_outline_rounded),
                                    title: ScrambleText(T.get('trash')),
                                    trailing:
                                        const Icon(Icons.chevron_right_rounded),
                                    onTap: _openTrash,
                                  ),
                                ],
                              ),
                            ),
                            _buildSectionHeading('settingsDisplay'),
                            Card(
                              key: _tourDisplayKey,
                              clipBehavior: Clip.antiAlias,
                              child: Column(
                                children: [
                                  ListTile(
                                    leading: _lead(Icons.palette_rounded),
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
                                      builder: (context, accent, _) =>
                                          CircleAvatar(
                                        radius: 11,
                                        backgroundColor:
                                            AppThemes.accents[accent],
                                      ),
                                    ),
                                    onTap: _chooseTheme,
                                  ),
                                  const Divider(height: 1, indent: 72),
                                  ListTile(
                                    leading: _lead(Icons.language_rounded),
                                    title: ScrambleText(T.get('language')),
                                    subtitle: _oneLine(T.get(currentLang == 'th'
                                        ? 'thaiLanguage'
                                        : 'englishLanguage')),
                                    trailing:
                                        const Icon(Icons.chevron_right_rounded),
                                    onTap: _chooseLanguage,
                                  ),
                                ],
                              ),
                            ),
                            // The widget belongs to a phone's home screen.
                            if (!kIsWeb) ...[
                              _buildSectionHeading('settingsWidget'),
                              Card(
                                clipBehavior: Clip.antiAlias,
                                child: ValueListenableBuilder<bool>(
                                  valueListenable:
                                      HomeWidgetService.showAmounts,
                                  builder: (context, show, _) => SwitchListTile(
                                    key: const ValueKey(
                                        'settings-widget-amounts'),
                                    secondary: _lead(Icons.widgets_rounded),
                                    title: ScrambleText(
                                        T.get('widgetShowAmounts')),
                                    subtitle: Text(
                                      '${T.get(show ? 'widgetShowAmountsOn' : 'widgetShowAmountsOff')}\n${T.get('widgetHowTo')}',
                                    ),
                                    isThreeLine: true,
                                    value: show,
                                    onChanged: HomeWidgetService.setShowAmounts,
                                  ),
                                ),
                              ),
                            ],
                            _buildSectionHeading('settingsPrivacy'),
                            Card(
                              clipBehavior: Clip.antiAlias,
                              child: Column(
                                children: [
                                  ListTile(
                                    key: const ValueKey('settings-export'),
                                    leading: _lead(Icons.download_rounded),
                                    title: ScrambleText(T.get('exportTitle')),
                                    subtitle: _oneLine(T.get('exportSubtitle')),
                                    trailing: _exporting
                                        ? const SizedBox(
                                            width: 20,
                                            height: 20,
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2))
                                        : const Icon(
                                            Icons.chevron_right_rounded),
                                    onTap: _exporting ? null : _exportData,
                                  ),
                                  if (NoahSyncService.available) ...[
                                    const Divider(height: 1, indent: 72),
                                    ValueListenableBuilder<NoahSyncState>(
                                      valueListenable: NoahSyncService.state,
                                      builder: (context, state, _) =>
                                          SwitchListTile(
                                        key: const ValueKey('settings-noah'),
                                        secondary:
                                            _lead(Icons.insights_rounded),
                                        title: ScrambleText(T.get('noahSync')),
                                        subtitle: Text(T.get(switch (state) {
                                          NoahSyncState.off => 'noahSyncOff',
                                          NoahSyncState.waiting =>
                                            'noahSyncWaiting',
                                          NoahSyncState.sent => 'noahSyncSent',
                                          NoahSyncState.away => 'noahSyncAway',
                                        })),
                                        value: state != NoahSyncState.off,
                                        onChanged: NoahSyncService.setEnabled,
                                      ),
                                    ),
                                  ],
                                  const Divider(height: 1, indent: 72),
                                  ListTile(
                                    key: const ValueKey('settings-privacy'),
                                    leading: _lead(Icons.privacy_tip_rounded),
                                    title: ScrambleText(T.get('privacyTitle')),
                                    subtitle:
                                        _oneLine(T.get('privacySubtitle')),
                                    trailing:
                                        const Icon(Icons.chevron_right_rounded),
                                    onTap: () => Navigator.of(context).push(
                                      MaterialPageRoute(
                                          builder: (_) => PrivacyScreen(
                                              onExport: _exportData)),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            _buildSectionHeading('settingsHelp'),
                            Card(
                              key: _tourHelpKey,
                              clipBehavior: Clip.antiAlias,
                              child: ListTile(
                                leading: _lead(Icons.school_rounded),
                                title: ScrambleText(T.get('settingsTourAgain')),
                                trailing: const Icon(Icons.replay_rounded),
                                onTap: () async {
                                  await CoachTour.resetAll();
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                          content: Text(
                                              T.get('settingsTourAgainDone'))));
                                },
                              ),
                            ),
                            _buildSectionHeading('about'),
                            Card(
                              clipBehavior: Clip.antiAlias,
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 6),
                                leading: const AppLogo(size: 40),
                                title: ScrambleText(T.get('aboutTitle')),
                                subtitle: _oneLine(T
                                    .get('app_version')
                                    .replaceAll(
                                        '{version}', appBuildName ?? '—')),
                                trailing:
                                    const Icon(Icons.chevron_right_rounded),
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => const AboutScreen()),
                                ),
                              ),
                            ),
                          ],
                        )),
            ));
      },
    );
  }
}
