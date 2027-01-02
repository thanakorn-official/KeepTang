class TransactionModel {
  final String id;
  final String title;
  final double amount;
  final DateTime date;
  final bool isExpense;
  final String category;
  final String paymentMethod;
  final DateTime? updatedAt;
  final double vatAmount;
  final String taxId;
  final String branchCode;
  final String invoiceNo;
  final String referenceNumber;
  String get transactionNo => referenceNumber;
  final String customerName;
  final bool hiddenFromDashboard;

  /// When the user hid the entry by hand (null for entries hidden before
  /// this was recorded, and for future-dated entries hidden automatically).
  /// An entry hidden after an account's balance was typed takes its money
  /// out of that balance; one hidden before it was already left out of it.
  final DateTime? hiddenAt;

  /// File name of the original slip kept on this device (see
  /// `SlipImageStore`); empty when the transaction did not come from a slip.
  final String slipImage;

  /// Set on an account's automatic "fill" entry (the income or spending the
  /// slips did not show, see BalanceFillService): the account's id.
  final String balanceFillFor;

  /// Id of the entry this one was split off from.
  final String splitFrom;

  /// Shared by the two legs of a transfer between the user's accounts.
  final String transferId;

  bool get isBalanceFill => balanceFillFor.isNotEmpty;

  /// In the trash. Until the server has answered, the time of deletion is
  /// still empty, but the field is there: restoring takes it away.
  static bool inTrash(Map<String, dynamic> data) =>
      data.containsKey('deletedAt');

  TransactionModel({
    required this.id,
    required this.title,
    required this.amount,
    required this.date,
    required this.isExpense,
    required this.category,
    this.paymentMethod = 'cash',
    this.updatedAt,
    double? vatAmount,
    this.taxId = '',
    this.branchCode = '',
    String? invoiceNo,
    String transactionNo = '',
    String? referenceNumber,
    String? customerName,
    this.hiddenFromDashboard = false,
    this.hiddenAt,
    this.slipImage = '',
    this.balanceFillFor = '',
    this.splitFrom = '',
    this.transferId = '',
  })  : vatAmount = vatAmount ?? amount - (amount / 1.07),
        invoiceNo = invoiceNo ?? id,
        referenceNumber = (referenceNumber ?? transactionNo).trim(),
        customerName = customerName ?? title;

  factory TransactionModel.fromMap(Map<String, dynamic> map) {
    return TransactionModel(
      id: map['id'] ?? '',
      title: map['title'] ?? '',
      amount: (map['amount'] as num).toDouble(),
      date: DateTime.parse(map['date']),
      isExpense: map['isExpense'] == 1 || map['isExpense'] == true,
      category: map['category'] ?? 'อื่นๆ',
      paymentMethod: map['paymentMethod'] ?? 'cash',
      updatedAt:
          map['updatedAt'] != null ? DateTime.parse(map['updatedAt']) : null,
      vatAmount: (map['vatAmount'] as num?)?.toDouble(),
      taxId: map['taxId'] ?? '',
      branchCode: map['branchCode'] ?? '',
      invoiceNo: map['invoiceNo'],
      referenceNumber:
          (map['referenceNumber'] ?? map['transactionNo'])?.toString(),
      customerName: map['customerName'],
      hiddenFromDashboard: map['hiddenFromDashboard'] == true,
      hiddenAt: DateTime.tryParse('${map['hiddenAt'] ?? ''}'),
      slipImage: map['slipImage']?.toString() ?? '',
      balanceFillFor: map['balanceFillFor']?.toString() ?? '',
      splitFrom: map['splitFrom']?.toString() ?? '',
      transferId: map['transferId']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'amount': amount,
      'date': date.toIso8601String(),
      'isExpense': isExpense ? 1 : 0,
      'category': category,
      'paymentMethod': paymentMethod,
      'vatAmount': vatAmount,
      'taxId': taxId,
      'branchCode': branchCode,
      'invoiceNo': invoiceNo,
      ...referenceFields(referenceNumber),
      'customerName': customerName,
      'hiddenFromDashboard': hiddenFromDashboard,
      if (hiddenAt != null) 'hiddenAt': hiddenAt!.toIso8601String(),
      if (slipImage.isNotEmpty) 'slipImage': slipImage,
      if (balanceFillFor.isNotEmpty) 'balanceFillFor': balanceFillFor,
      if (splitFrom.isNotEmpty) 'splitFrom': splitFrom,
      if (transferId.isNotEmpty) 'transferId': transferId,
      if (updatedAt != null) 'updatedAt': updatedAt!.toIso8601String(),
    };
  }

  /// True when [date] falls on a day after today: such an entry is a
  /// forward (advance) transaction and starts hidden from the dashboard.
  static bool isFutureDay(DateTime date, {DateTime? now}) {
    final n = now ?? DateTime.now();
    return DateTime(date.year, date.month, date.day)
        .isAfter(DateTime(n.year, n.month, n.day));
  }

  static Map<String, String> referenceFields(String value) {
    final number = value.trim();
    return {
      'referenceNumber': number,
      'transactionNo': number,
    };
  }
}
