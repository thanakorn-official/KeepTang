import '../utils/money.dart';

enum PaymentAccountType { bank, eWallet, cash }

enum BalanceAdjustmentKind {
  /// Balance the user typed when creating the account.
  opening,

  /// Manual correction made later by the user.
  manual,
}

/// A user-owned payment account. [name] is also the string stored in
/// `TransactionModel.paymentMethod`, so the existing dashboard keeps working.
class PaymentAccount {
  const PaymentAccount({
    required this.id,
    required this.ownerScope,
    required this.type,
    required this.name,
    required this.referenceBalanceSatang,
    required this.referenceAt,
    this.bankName,
    this.accountSuffix,
    this.createdFromSlip = false,
    this.historyComplete = false,
  });

  /// Stable identifier, independent of the display name.
  final String id;

  /// `GuestService.workspaceScope` of the owner (`guest:<id>` / `member:<uid>`).
  final String ownerScope;
  final PaymentAccountType type;
  final String name;

  /// Optional bank / wallet brand, e.g. "KBank". Never set for cash.
  final String? bankName;

  /// Last digits of the account number when known (used for slip matching).
  final String? accountSuffix;

  /// The balance the user declared at [referenceAt]. All historical balances
  /// are derived backwards from this value.
  final int referenceBalanceSatang;
  final DateTime referenceAt;
  final bool createdFromSlip;

  /// True only when the user has confirmed every transaction since the
  /// account began is recorded. Otherwise balances are only estimates.
  final bool historyComplete;

  PaymentAccount copyWith({
    PaymentAccountType? type,
    String? name,
    String? bankName,
    String? accountSuffix,
    int? referenceBalanceSatang,
    DateTime? referenceAt,
    bool? historyComplete,
  }) =>
      PaymentAccount(
        id: id,
        ownerScope: ownerScope,
        type: type ?? this.type,
        name: name ?? this.name,
        bankName: bankName ?? this.bankName,
        accountSuffix: accountSuffix ?? this.accountSuffix,
        referenceBalanceSatang:
            referenceBalanceSatang ?? this.referenceBalanceSatang,
        referenceAt: referenceAt ?? this.referenceAt,
        createdFromSlip: createdFromSlip,
        historyComplete: historyComplete ?? this.historyComplete,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'ownerScope': ownerScope,
        'type': type.name,
        'name': name,
        if (bankName != null) 'bankName': bankName,
        if (accountSuffix != null) 'accountSuffix': accountSuffix,
        'referenceBalanceSatang': referenceBalanceSatang,
        'referenceAt': referenceAt.toIso8601String(),
        'createdFromSlip': createdFromSlip,
        'historyComplete': historyComplete,
      };

  static PaymentAccount? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    try {
      final type = PaymentAccountType.values.firstWhere(
        (t) => t.name == raw['type'],
        orElse: () => PaymentAccountType.cash,
      );
      return PaymentAccount(
        id: raw['id'] as String,
        ownerScope: raw['ownerScope'] as String? ?? '',
        type: type,
        name: raw['name'] as String,
        bankName: raw['bankName'] as String?,
        accountSuffix: raw['accountSuffix'] as String?,
        referenceBalanceSatang: (raw['referenceBalanceSatang'] as num).toInt(),
        referenceAt: DateTime.parse(raw['referenceAt'] as String),
        createdFromSlip: raw['createdFromSlip'] as bool? ?? false,
        historyComplete: raw['historyComplete'] as bool? ?? false,
      );
    } catch (_) {
      return null;
    }
  }

  String get displayBalance => Money.format(referenceBalanceSatang);
}

/// One append-only entry of the balance audit trail. Entries are never
/// edited or deleted; a correction is a new entry.
class BalanceAdjustment {
  const BalanceAdjustment({
    required this.id,
    required this.accountId,
    required this.kind,
    required this.previousBalanceSatang,
    required this.newBalanceSatang,
    required this.effectiveAt,
    required this.createdAt,
    this.reason = '',
  });

  final String id;
  final String accountId;
  final BalanceAdjustmentKind kind;
  final int previousBalanceSatang;
  final int newBalanceSatang;
  final DateTime effectiveAt;
  final DateTime createdAt;
  final String reason;

  int get deltaSatang => newBalanceSatang - previousBalanceSatang;

  Map<String, dynamic> toJson() => {
        'id': id,
        'accountId': accountId,
        'kind': kind.name,
        'previous': previousBalanceSatang,
        'next': newBalanceSatang,
        'effectiveAt': effectiveAt.toIso8601String(),
        'createdAt': createdAt.toIso8601String(),
        'reason': reason,
      };

  static BalanceAdjustment? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    try {
      return BalanceAdjustment(
        id: raw['id'] as String,
        accountId: raw['accountId'] as String,
        kind: BalanceAdjustmentKind.values.firstWhere(
          (k) => k.name == raw['kind'],
          orElse: () => BalanceAdjustmentKind.manual,
        ),
        previousBalanceSatang: (raw['previous'] as num).toInt(),
        newBalanceSatang: (raw['next'] as num).toInt(),
        effectiveAt: DateTime.parse(raw['effectiveAt'] as String),
        createdAt: DateTime.parse(raw['createdAt'] as String),
        reason: raw['reason'] as String? ?? '',
      );
    } catch (_) {
      return null;
    }
  }
}
