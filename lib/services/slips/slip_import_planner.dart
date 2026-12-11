import '../../models/payment_account.dart';
import '../../utils/money.dart';
import 'duplicate_detector.dart';
import 'slip_ocr_parser.dart';
import 'slip_party_extractor.dart';
import 'slip_qr.dart';

enum SlipKind { income, expense, transfer }

enum SlipStatus { notSlip, duplicate, needsReview, ready }

enum ReviewReason {
  missingAmount,
  missingTime,
  noReference,
  directionUnknown,
  accountUnknown,
  possibleDuplicate,
}

/// An account that does not exist yet and would be created if the user
/// confirms. Never a cash account.
class NewAccountProposal {
  const NewAccountProposal({
    required this.bankName,
    required this.type,
    this.accountSuffix,
  });
  final String bankName;
  final PaymentAccountType type;
  final String? accountSuffix;
}

/// One key per bank and account number.
String proposalKey(NewAccountProposal p) =>
    '${p.bankName}|${p.accountSuffix ?? ''}';

/// The distinct new accounts among [proposals], in the order found: every
/// slip's account can then be picked for any other slip, so one paid into
/// the user's other account is booked on it even before it is created.
Map<String, NewAccountProposal> collectProposals(
    Iterable<NewAccountProposal?> proposals) {
  final found = <String, NewAccountProposal>{};
  for (final p in proposals) {
    if (p != null) found.putIfAbsent(proposalKey(p), () => p);
  }
  return found;
}

/// "KBank", or "KBank ··6087" when two found accounts share the bank.
String proposalLabel(NewAccountProposal p, Iterable<NewAccountProposal> all) {
  final suffix = p.accountSuffix;
  final shared = all.where((o) => o.bankName == p.bankName).length > 1;
  return shared && suffix != null && suffix.isNotEmpty
      ? '${p.bankName} ··$suffix'
      : p.bankName;
}

class SlipImportCandidate {
  const SlipImportCandidate({
    required this.status,
    required this.kind,
    required this.reviewReasons,
    required this.at,
    this.amountSatang,
    this.referenceNumber,
    this.title = '',
    this.sender,
    this.recipient,
    this.fromAccount,
    this.toAccount,
    this.newFromAccount,
    this.newToAccount,
    this.duplicate,
    this.issuerBank,
  });

  final SlipStatus status;
  final SlipKind kind;
  final Set<ReviewReason> reviewReasons;
  final DateTime at;
  final int? amountSatang;
  final String? referenceNumber;
  final String title;
  final String? sender;
  final String? recipient;

  /// Existing accounts reused for this slip.
  final PaymentAccount? fromAccount;
  final PaymentAccount? toAccount;

  /// Accounts that would be created on confirmation.
  final NewAccountProposal? newFromAccount;
  final NewAccountProposal? newToAccount;
  final DuplicateResult? duplicate;

  /// Bank the slip came from (display only; null when unreadable).
  final String? issuerBank;
}

class SlipImportPlanner {
  SlipImportPlanner._();

  static const _walletBanks = {'TrueMoney', 'LINE Pay', 'ShopeePay'};

  static PaymentAccount? _match(
    List<PaymentAccount> accounts,
    String? bank,
    String? suffix,
  ) {
    if (bank == null) return null;
    final sameBank = accounts
        .where((a) =>
            a.type != PaymentAccountType.cash &&
            (a.bankName ?? '').toLowerCase() == bank.toLowerCase())
        .toList();
    if (sameBank.isEmpty) return null;
    // Slips of one bank are kept together: the account whose suffix matches
    // when there is one, otherwise the first account of that bank.
    if (suffix != null) {
      final bySuffix = sameBank.where((a) => a.accountSuffix == suffix);
      if (bySuffix.isNotEmpty) return bySuffix.first;
    }
    return sameBank.first;
  }

  static String _normName(String? name) => (name ?? '')
      .toLowerCase()
      .replaceAll(RegExp(r'[\s.]+'), '')
      .replaceFirst(RegExp(r'^(นาย|นางสาว|นาง|น\.ส|คุณ|mr|mrs|ms|miss)'), '');

  static NewAccountProposal? _propose(String? bank, String? suffix) {
    // PromptPay is a rail, not an account; cash is never inferred from slips.
    if (bank == null || bank == 'PromptPay') return null;
    // One proposal per bank: the account suffix is deliberately dropped so
    // every slip of a bank is merged into a single new account.
    return NewAccountProposal(
      bankName: bank,
      type: _walletBanks.contains(bank)
          ? PaymentAccountType.eWallet
          : PaymentAccountType.bank,
    );
  }

  static SlipImportCandidate plan({
    required SlipOcrResult ocr,
    required String rawText,
    required List<PaymentAccount> accounts,
    required List<DuplicateProbe> existing,
    required DateTime fallbackAt,
    String? logoBank,
    SlipQr? qr,
  }) {
    // A date line whose month OCR garbled still gives day, year and time;
    // the photo's own date supplies the month when its day and year agree
    // (slips are saved the moment the transfer is made).
    final partial = ocr.partialDate;
    final fromPhoto = ocr.date == null &&
        partial != null &&
        partial.day == fallbackAt.day &&
        partial.year == fallbackAt.year;
    final at = ocr.date ??
        (fromPhoto
            ? DateTime(fallbackAt.year, fallbackAt.month, partial.day!,
                partial.hour, partial.minute)
            : fallbackAt);
    final hasTime = ocr.hasTime || fromPhoto;
    // A valid verification QR code is printed only on bank slips, so it
    // settles the question even when the text reads poorly (a screenshot
    // with the phone's status bar, a cropped or dark image).
    final isSlip = qr != null ||
        ocr.looksLikeTransferSlip ||
        (ocr.hasSlipHint && ocr.amount != null);
    final parties = SlipPartyExtractor.extract(rawText);
    final amount = ocr.amount == null ? null : Money.fromBaht(ocr.amount!);

    if (!isSlip) {
      return SlipImportCandidate(
        status: SlipStatus.notSlip,
        kind: SlipKind.expense,
        reviewReasons: const {},
        at: at,
      );
    }

    // Slips are produced by the sender's own bank app, so the issuer is the
    // best evidence for the source account when the body names no bank.
    // [logoBank] is the bank whose logo was found in the image; it only
    // fills in when the text did not name the issuer. The QR code's bank
    // code beats both when they disagree with it.
    final issuer = SlipQr.resolveIssuer(qr,
        textIssuer: parties.issuerBank, logoBank: logoBank);
    final sourceBank =
        parties.sourceBank ?? (parties.incoming == true ? null : issuer);
    final from = _match(accounts, sourceBank, parties.senderAccountSuffix);
    var to = _match(
        accounts, parties.destinationBank, parties.recipientAccountSuffix);
    final reasons = <ReviewReason>{};

    // The recipient merely banking where the user also has an account does
    // not make it the user's own account. Treat the recipient as "mine" only
    // with real evidence: the account suffix matches, or the recipient has
    // the sender's name.
    bool ownRecipient(PaymentAccount? a) {
      if (a == null) return false;
      final suffix = parties.recipientAccountSuffix;
      if (suffix != null && a.accountSuffix == suffix) return true;
      final s = _normName(parties.sender);
      final r = _normName(parties.recipient);
      return s.isNotEmpty && s == r;
    }

    if (parties.incoming != true && !ownRecipient(to)) to = null;

    SlipKind kind;
    NewAccountProposal? newFrom;
    NewAccountProposal? newTo;
    if (from != null && to != null && from.id != to.id) {
      kind = SlipKind.transfer;
    } else if (from != null) {
      kind = SlipKind.expense;
    } else if (to != null) {
      kind = SlipKind.income;
    } else if (parties.incoming == true) {
      kind = SlipKind.income;
      newTo = _propose(parties.destinationBank, parties.recipientAccountSuffix);
    } else if (sourceBank != null) {
      kind = SlipKind.expense;
      newFrom = _propose(sourceBank, parties.senderAccountSuffix);
    } else {
      kind = SlipKind.expense;
      reasons.add(ReviewReason.directionUnknown);
    }
    if (from == null && to == null && newFrom == null && newTo == null) {
      reasons.add(ReviewReason.accountUnknown);
    }
    if (amount == null) reasons.add(ReviewReason.missingAmount);
    if (!hasTime) reasons.add(ReviewReason.missingTime);
    if ((ocr.referenceNumber ?? '').trim().isEmpty ||
        ocr.hasTruncatedReference) {
      reasons.add(ReviewReason.noReference);
    }

    DuplicateResult? duplicate;
    if (amount != null) {
      duplicate = DuplicateDetector.check(
        DuplicateProbe(
          amountSatang: amount,
          at: at,
          hasTime: hasTime,
          referenceNumber: ocr.referenceNumber,
          accountName: (from ?? to)?.name,
          counterparty:
              kind == SlipKind.income ? parties.sender : parties.recipient,
        ),
        existing,
      );
      if (duplicate.verdict == DuplicateVerdict.ambiguous) {
        reasons.add(ReviewReason.possibleDuplicate);
      }
    }

    final status = duplicate?.verdict == DuplicateVerdict.duplicate
        ? SlipStatus.duplicate
        : reasons.isEmpty
            ? SlipStatus.ready
            : SlipStatus.needsReview;

    return SlipImportCandidate(
      status: status,
      kind: kind,
      reviewReasons: reasons,
      at: at,
      amountSatang: amount,
      referenceNumber: ocr.referenceNumber,
      title: ocr.title ?? '',
      sender: parties.sender,
      recipient: parties.recipient,
      fromAccount: from,
      toAccount: to,
      newFromAccount: newFrom,
      newToAccount: newTo,
      duplicate: duplicate,
      issuerBank: issuer ??
          parties.sourceBank ??
          (parties.destinationBank == 'PromptPay'
              ? null
              : parties.destinationBank),
    );
  }
}
