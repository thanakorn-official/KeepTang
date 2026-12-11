import 'slip_ocr_parser.dart';

/// The verification QR code printed on Thai bank slips.
///
/// Banks print a small QR code (Bank of Thailand "slip verification" format,
/// EMVCo-style tag-length-value) on every transfer slip:
///
///   00 [ 00: API id "000001", 01: sending bank code, 02: transaction ref ]
///   51 country code "TH"
///   91 CRC-16/CCITT of everything before its value
///
/// It names the sending bank exactly and carries the transaction reference
/// without OCR errors, but no amount, date or names. TrueMoney wallet-to-
/// wallet slips use their own variant (00 [00:"01", 01:"01", 02:"P2P", 03:
/// transaction id, ...]) without the country tag.
///
/// Measured on the sample slips (assets/slip): every code that decoded had a
/// valid CRC (1175/1175), and its reference equals the printed one on all
/// K PLUS (77) and Dime! (6) slips.
class SlipQr {
  const SlipQr({
    required this.bankCode,
    required this.reference,
    this.trueMoneyP2P = false,
  });

  /// Three-digit Thai bank code of the sending bank ("004" = KBank).
  final String bankCode;

  /// Transaction reference, exactly as encoded.
  final String reference;

  /// A TrueMoney wallet-to-wallet slip (its own QR variant).
  final bool trueMoneyP2P;

  /// Bank codes as named elsewhere in the app (SlipPartyExtractor).
  static const bankNames = {
    '002': 'Bangkok Bank',
    '004': 'KBank',
    '006': 'Krungthai',
    '011': 'TTB',
    '014': 'SCB',
    '022': 'CIMB',
    '024': 'UOB',
    '025': 'Krungsri',
    '030': 'GSB',
    '033': 'GHB',
    '034': 'BAAC',
    '067': 'TISCO',
    '069': 'KKP',
    '070': 'ICBC',
    '073': 'LH Bank',
  };

  /// Apps whose slips carry another bank's code: the app is the better
  /// name for the account, and the code only has to agree with it.
  static const _appCodes = {
    'PaoTang': {'006'}, // Krungthai's wallet
    'Dime': {'069'}, // by Kiatnakin Phatra
    'TrueMoney': {'025'}, // the sample TrueMoney slips ("APF…") carry 025
  };

  /// The bank or app the slip came from, or null for an unknown code.
  String? get bank => trueMoneyP2P ? 'TrueMoney' : bankNames[bankCode];

  /// Parses a decoded QR payload. Null for anything that is not a slip
  /// verification code (PromptPay "pay me" codes, links, other QR codes)
  /// or whose checksum does not match.
  static SlipQr? parse(String? payload) {
    if (payload == null) return null;
    final text = payload.trim();
    if (text.length < 12 || !_crcMatches(text)) return null;
    final top = _tlv(text);
    if (top == null) return null;
    final inner = _tlv(top['00'] ?? '');
    if (inner == null) return null;
    if (inner['00'] == '000001' && top['51'] == 'TH') {
      final code = inner['01'] ?? '';
      final ref = inner['02'] ?? '';
      if (!RegExp(r'^\d{3}$').hasMatch(code) || !_refShape.hasMatch(ref)) {
        return null;
      }
      return SlipQr(bankCode: code, reference: ref);
    }
    if (inner['00'] == '01' && inner['02'] == 'P2P') {
      final ref = inner['03'] ?? '';
      if (!_refShape.hasMatch(ref)) return null;
      return SlipQr(bankCode: '', reference: ref, trueMoneyP2P: true);
    }
    return null;
  }

  /// First slip code among several decoded payloads.
  static SlipQr? firstOf(Iterable<String?> payloads) {
    for (final p in payloads) {
      final qr = parse(p);
      if (qr != null) return qr;
    }
    return null;
  }

  static final _refShape = RegExp(r'^[0-9A-Za-z]{8,40}$');

  /// The issuer to show: the bank in the code, unless the text or the logo
  /// names an app that legitimately carries that code (PaoTang with
  /// Krungthai's), or names the same bank. A text or logo reading that
  /// disagrees with the code loses to the code.
  static String? resolveIssuer(
    SlipQr? qr, {
    String? textIssuer,
    String? logoBank,
  }) {
    if (qr == null) return textIssuer ?? logoBank;
    if (qr.trueMoneyP2P) return 'TrueMoney';
    for (final candidate in [textIssuer, logoBank]) {
      if (candidate == null) continue;
      if (bankNames[qr.bankCode] == candidate) return candidate;
      if (_appCodes[candidate]?.contains(qr.bankCode) ?? false) {
        return candidate;
      }
    }
    return qr.bank ?? textIssuer ?? logoBank;
  }

  /// Codes whose reference is known to be the one printed on the slip.
  static const _printedRefCodes = {'004', '069'};

  /// [ocr] with what the code proves: it is a slip, and (where the code's
  /// reference is the printed one, or OCR found none) its reference.
  SlipOcrResult applyTo(SlipOcrResult ocr) {
    final ocrRef = ocr.referenceNumber;
    final takeRef = ocrRef == null ||
        ocrRef.trim().isEmpty ||
        ocr.hasTruncatedReference ||
        _printedRefCodes.contains(bankCode);
    return SlipOcrParser.withReferenceDate(SlipOcrResult(
      title: ocr.title,
      amount: ocr.amount,
      date: ocr.date,
      hasTime: ocr.hasTime,
      timestampConfidence: ocr.timestampConfidence,
      transactionNumber: takeRef ? reference : ocrRef,
      referenceConfidence: takeRef ? 10 : ocr.referenceConfidence,
      looksLikeTransferSlip: true,
      hasSlipHint: true,
      rawText: ocr.rawText,
      partialDate: ocr.partialDate,
    ));
  }

  static Map<String, String>? _tlv(String s) {
    final out = <String, String>{};
    var i = 0;
    while (i < s.length) {
      if (i + 4 > s.length) return null;
      final tag = s.substring(i, i + 2);
      final len = int.tryParse(s.substring(i + 2, i + 4));
      if (len == null || i + 4 + len > s.length) return null;
      out[tag] = s.substring(i + 4, i + 4 + len);
      i += 4 + len;
    }
    return out;
  }

  /// CRC-16/CCITT-FALSE over everything up to and including "9104".
  static bool _crcMatches(String s) {
    final at = s.length - 8;
    if (at < 0 || s.substring(at, at + 4) != '9104') return false;
    return crc16(s.substring(0, at + 4)) == s.substring(at + 4).toUpperCase();
  }

  static String crc16(String s) {
    var crc = 0xFFFF;
    for (final b in s.codeUnits) {
      crc ^= (b & 0xFF) << 8;
      for (var k = 0; k < 8; k++) {
        crc = (crc & 0x8000) != 0 ? ((crc << 1) ^ 0x1021) : (crc << 1);
        crc &= 0xFFFF;
      }
    }
    return crc.toRadixString(16).toUpperCase().padLeft(4, '0');
  }
}
