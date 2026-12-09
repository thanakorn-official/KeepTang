import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../onboarding/onboarding_config.dart';
import 'guest_service.dart';

/// A category the user ended up with after the Category step.
class CategoryChoice {
  const CategoryChoice({
    required this.name,
    required this.kind,
    required this.iconCode,
    required this.colorValue,
    this.isCustom = false,
  });
  final String name;
  final CategoryKind kind;
  final int iconCode;
  final int colorValue;
  final bool isCustom;
}

class OnboardingService {
  OnboardingService._();

  static const completedKey = 'app_onboarding_completed';
  static const kindsKey = 'app_category_kinds';
  static const autoScanKey = 'slip_auto_scan_enabled';

  static String _k(String key) => GuestService.workspacePreferenceKey(key);

  /// Onboarding is complete when the flag is set, or when a pre-existing
  /// workspace already has category/payment preferences (users who set up
  /// the app before this flow existed must not be sent through it again).
  static Future<bool> isCompleted([SharedPreferences? p]) async {
    final prefs = p ?? await SharedPreferences.getInstance();
    if (prefs.getString(_k(completedKey)) == 'true') return true;
    return prefs.getString(_k('app_categories_list')) != null ||
        prefs.getString(_k('app_payments_list')) != null;
  }

  static Future<void> markCompleted() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_k(completedKey), 'true');
    await GuestService.saveCustomSettings();
  }

  /// Clears the flag so Settings can re-run setup on request.
  static Future<void> reset() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_k(completedKey));
  }

  /// Auto scan is a per-device preference and is never synced; it is off
  /// until the user opts in AND the OS grants photo access.
  static Future<bool> autoScanEnabled() async =>
      (await SharedPreferences.getInstance()).getBool(_k(autoScanKey)) ?? false;

  static Future<void> setAutoScan(bool enabled) async =>
      (await SharedPreferences.getInstance()).setBool(_k(autoScanKey), enabled);

  static const lastAutoScanKey = 'slip_auto_scan_last';

  /// When auto scan last looked through the photos (null = never), so the
  /// next look only reads photos taken since then.
  static Future<DateTime?> lastAutoScan() async {
    final raw =
        (await SharedPreferences.getInstance()).getString(_k(lastAutoScanKey));
    return raw == null ? null : DateTime.tryParse(raw);
  }

  static Future<void> setLastAutoScan(DateTime at) async =>
      (await SharedPreferences.getInstance())
          .setString(_k(lastAutoScanKey), at.toIso8601String());

  /// Writes the chosen categories in the format the dashboard and Settings
  /// already read (name list + icon/color maps) plus an income/expense map.
  static Future<void> saveCategories(
    List<CategoryChoice> choices, {
    required String reservedName,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final names = [for (final c in choices) c.name, reservedName];
    await prefs.setString(_k('app_categories_list'), jsonEncode(names));
    await prefs.setString(_k('app_category_icon_codes'),
        jsonEncode({for (final c in choices) c.name: c.iconCode}));
    await prefs.setString(_k('app_category_color_values'),
        jsonEncode({for (final c in choices) c.name: c.colorValue}));
    await prefs.setString(_k(kindsKey),
        jsonEncode({for (final c in choices) c.name: c.kind.name}));
    await GuestService.saveCustomSettings();
  }

  static Future<Map<String, CategoryKind>> loadKinds() async {
    final raw = (await SharedPreferences.getInstance()).getString(_k(kindsKey));
    if (raw == null) return {};
    try {
      return {
        for (final e in (jsonDecode(raw) as Map).entries)
          '${e.key}':
              e.value == 'income' ? CategoryKind.income : CategoryKind.expense,
      };
    } catch (_) {
      return {};
    }
  }
}
