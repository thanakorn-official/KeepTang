import 'package:flutter/material.dart';

import '../models/payment_account.dart';
import '../services/onboarding_service.dart';
import '../services/slips/slip_reader_service.dart';
import '../utils/money.dart';
import 'onboarding_config.dart';

enum OnboardingStep {
  welcome,
  userType,
  auth,
  username,
  theme,
  categories,
  payments,
  slips,
  review,
  finish,
}

enum UserType { guest, account }

enum NameError { empty, tooLong, invalidChars }

enum CategoryError { empty, tooLong, duplicate, reserved }

/// Account being drafted in the Payment step; becomes a [PaymentAccount]
/// when onboarding is committed.
class PaymentDraft {
  PaymentDraft({
    required this.id,
    required this.type,
    required this.name,
    required this.balanceSatang,
    this.bankName,
    this.createdFromSlip = false,
    this.iconCode,
    this.colorValue,
  });
  final String id;
  final bool createdFromSlip;
  PaymentAccountType type;
  String name;
  String? bankName;
  int balanceSatang;

  /// Custom icon (code point) and colour (ARGB); null keeps the defaults.
  int? iconCode;
  int? colorValue;
}

/// Pure presentation-independent controller for the onboarding flow.
/// All validation and step rules live here so they can be unit tested.
class OnboardingState extends ChangeNotifier {
  OnboardingState({
    this.config = OnboardingConfig.standard,
    this.userType,
    OnboardingStep start = OnboardingStep.welcome,
    String username = '',
    this.identityReady = false,
  })  : _step = start,
        _username = username {
    _selected = {for (final c in config.defaultCategories) c.name};
  }

  final OnboardingConfig config;

  /// True when a Guest/Account identity already exists (resumed setup), so
  /// the user-type, auth and username steps are not shown again.
  final bool identityReady;
  UserType? userType;
  OnboardingStep _step;
  String _username;
  bool autoScanEnabled = false;
  bool slipSetupVisited = false;

  late Set<String> _selected;
  final List<CategoryChoice> _custom = [];
  final List<PaymentDraft> _payments = [];

  OnboardingStep get step => _step;
  String get username => _username;
  List<CategoryChoice> get customCategories => List.unmodifiable(_custom);
  List<PaymentDraft> get payments => List.unmodifiable(_payments);
  Set<String> get selectedDefaultNames => Set.unmodifiable(_selected);

  // ---- step order ----------------------------------------------------

  /// Identity first: Guest/Account and the name come right after "Get
  /// started"; categories, slips and accounts are set up afterwards.
  List<OnboardingStep> get steps => [
        OnboardingStep.welcome,
        if (!identityReady) OnboardingStep.userType,
        if (!identityReady && userType == UserType.account) OnboardingStep.auth,
        if (!identityReady) OnboardingStep.username,
        // The look of the app is chosen right after the name.
        if (!identityReady) OnboardingStep.theme,
        OnboardingStep.categories,
        // Slips come first: they can propose the accounts (banks) the next
        // step then lists, with balances still to be confirmed.
        if (SlipReaderService.supported) OnboardingStep.slips,
        OnboardingStep.payments,
        OnboardingStep.review,
        OnboardingStep.finish,
      ];

  static const optionalSteps = {
    OnboardingStep.categories,
    OnboardingStep.payments,
    OnboardingStep.slips,
  };

  bool canSkip(OnboardingStep s) => optionalSteps.contains(s);

  /// Progress over the user-facing setup steps (welcome excluded).
  int get stepNumber => steps.indexOf(_step);
  int get stepCount => steps.length - 1;
  double get progress => stepNumber <= 0 ? 0 : stepNumber / stepCount;

  bool canContinue() => switch (_step) {
        OnboardingStep.userType => userType != null,
        OnboardingStep.username => validateUsername(_username) == null,
        _ => true,
      };

  void goTo(OnboardingStep s) {
    _step = s;
    notifyListeners();
  }

  /// Advances to the next step. Username can never be bypassed.
  bool next() {
    if (!canContinue()) return false;
    final i = steps.indexOf(_step);
    if (i < 0 || i >= steps.length - 1) return false;
    _step = steps[i + 1];
    notifyListeners();
    return true;
  }

  /// Skipping resets nothing already entered; the step is simply passed.
  bool skip() {
    if (!canSkip(_step)) return false;
    if (_step == OnboardingStep.slips) slipSetupVisited = false;
    return next();
  }

  bool back() {
    final i = steps.indexOf(_step);
    if (i <= 0) return false;
    _step = steps[i - 1];
    notifyListeners();
    return true;
  }

  void selectUserType(UserType type) {
    userType = type;
    notifyListeners();
  }

  // ---- username ------------------------------------------------------

  static NameError? validateUsername(String raw) {
    final name = raw.trim();
    if (name.isEmpty) return NameError.empty;
    if (name.runes.length > 40) return NameError.tooLong;
    // Control characters and names with no letter/digit at all are invalid.
    if (RegExp(r'[\u0000-\u001F\u007F]').hasMatch(name) ||
        !RegExp(r'[A-Za-z0-9ก-๙]').hasMatch(name)) {
      return NameError.invalidChars;
    }
    return null;
  }

  void setUsername(String value) {
    _username = value;
    notifyListeners();
  }

  // ---- categories ----------------------------------------------------

  int get selectedCategoryCount => _selected.length + _custom.length;

  bool isSelected(String name) => _selected.contains(name);

  void toggleDefault(String name) {
    if (!_selected.remove(name)) _selected.add(name);
    notifyListeners();
  }

  void setAllDefaults(bool selected) {
    _selected = selected
        ? {for (final c in config.defaultCategories) c.name}
        : <String>{};
    notifyListeners();
  }

  CategoryError? validateCategoryName(String raw, {String? editing}) {
    final name = raw.trim();
    if (name.isEmpty) return CategoryError.empty;
    if (name.runes.length > 30) return CategoryError.tooLong;
    if (name == config.reservedCategoryName) return CategoryError.reserved;
    final lower = name.toLowerCase();
    final taken = [
      ...config.defaultCategories.map((c) => c.name),
      ..._custom.map((c) => c.name),
    ];
    if (taken.any((n) => n.toLowerCase() == lower && n != editing)) {
      return CategoryError.duplicate;
    }
    return null;
  }

  CategoryError? addCustomCategory(String name, CategoryKind kind,
      {int? iconCode, int? colorValue}) {
    final error = validateCategoryName(name);
    if (error != null) return error;
    _custom.add(CategoryChoice(
      name: name.trim(),
      kind: kind,
      iconCode: iconCode ?? Icons.category_rounded.codePoint,
      colorValue: colorValue ?? Colors.blueGrey.toARGB32(),
      isCustom: true,
    ));
    notifyListeners();
    return null;
  }

  CategoryError? editCustomCategory(String oldName, String newName,
      {CategoryKind? kind}) {
    final error = validateCategoryName(newName, editing: oldName);
    if (error != null) return error;
    final i = _custom.indexWhere((c) => c.name == oldName);
    if (i < 0) return null;
    final old = _custom[i];
    _custom[i] = CategoryChoice(
      name: newName.trim(),
      kind: kind ?? old.kind,
      iconCode: old.iconCode,
      colorValue: old.colorValue,
      isCustom: true,
    );
    notifyListeners();
    return null;
  }

  void deleteCustomCategory(String name) {
    _custom.removeWhere((c) => c.name == name);
    notifyListeners();
  }

  /// Final categories: selected defaults then custom ones.
  List<CategoryChoice> get chosenCategories => [
        for (final c in config.defaultCategories)
          if (_selected.contains(c.name))
            CategoryChoice(
              name: c.name,
              kind: c.kind,
              iconCode: c.icon.codePoint,
              colorValue: c.color.toARGB32(),
            ),
        ..._custom,
      ];

  // ---- payment accounts ---------------------------------------------

  /// Returns a validation message key, or null when the draft is valid.
  String? validatePayment({
    required String name,
    required String balanceText,
    required PaymentAccountType type,
    String? editingId,
  }) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'obPaymentNameEmpty';
    if (trimmed.runes.length > 30) return 'obPaymentNameLong';
    if (trimmed == config.reservedCategoryName) return 'obPaymentNameReserved';
    if (_payments.any((p) =>
        p.id != editingId && p.name.toLowerCase() == trimmed.toLowerCase())) {
      return 'obPaymentNameDuplicate';
    }
    // The starting balance is mandatory (0 is allowed) and never negative; the
    // balance can still go below zero later, as transactions are recorded.
    if (Money.parse(balanceText) == null) return 'obBalanceInvalid';
    return null;
  }

  void upsertPayment(PaymentDraft draft) {
    final i = _payments.indexWhere((p) => p.id == draft.id);
    if (i < 0) {
      _payments.add(draft);
    } else {
      _payments[i] = draft;
    }
    notifyListeners();
  }

  void removePayment(String id) {
    _payments.removeWhere((p) => p.id == id);
    notifyListeners();
  }

  int get totalBalanceSatang =>
      _payments.fold(0, (sum, p) => sum + p.balanceSatang);

  // ---- slips staged during setup (written only after the identity exists)

  final List<StagedTransaction> _stagedTransactions = [];
  final List<StagedSlipPreview> _stagedSlips = [];

  List<StagedTransaction> get stagedTransactions =>
      List.unmodifiable(_stagedTransactions);
  List<StagedSlipPreview> get stagedSlips => List.unmodifiable(_stagedSlips);

  void stageImport(
    List<StagedTransaction> transactions,
    List<StagedSlipPreview> slips,
    List<PaymentDraft> newAccounts,
  ) {
    _stagedTransactions.addAll(transactions);
    _stagedSlips.addAll(slips);
    for (final a in newAccounts) {
      upsertPayment(a);
    }
    notifyListeners();
  }

  void setAutoScan(bool value) {
    autoScanEnabled = value;
    slipSetupVisited = true;
    notifyListeners();
  }
}

/// A transaction confirmed in the slip preview but not yet written. The id is
/// fixed up-front so a retried commit overwrites instead of duplicating.
class StagedTransaction {
  const StagedTransaction(this.id, this.data);
  final String id;
  final Map<String, dynamic> data;
}

/// What the review step shows for a staged slip: bank, amount and the sample
/// image the user can reopen.
class StagedSlipPreview {
  const StagedSlipPreview({
    required this.imagePath,
    required this.amountSatang,
    this.bank,
  });
  final String imagePath;
  final int amountSatang;
  final String? bank;
}
