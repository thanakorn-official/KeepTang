/// Best-effort extraction of banks and parties from raw slip OCR text.
/// OCR is unreliable: every field is nullable and callers must route
/// missing / low-confidence values to user review.
class SlipParties {
  const SlipParties({
    this.sender,
    this.recipient,
    this.sourceBank,
    this.destinationBank,
    this.incoming,
    this.recipientAccountSuffix,
    this.senderAccountSuffix,
    this.issuerBank,
  });

  final String? sender;
  final String? recipient;
  final String? sourceBank;
  final String? destinationBank;

  /// true = money received, false = money sent, null = could not tell.
  final bool? incoming;
  final String? recipientAccountSuffix;
  final String? senderAccountSuffix;

  /// Bank (or wallet) whose app produced the slip, from its header/branding
  /// text. PromptPay is a rail and is never reported as the issuer.
  final String? issuerBank;
}

class _Bank {
  _Bank(this.name, {this.thai = const [], List<String> latin = const []})
      : latin = [
          for (final l in latin)
            RegExp('(?<![a-z0-9])$l(?![a-z0-9])', caseSensitive: false),
        ];
  final String name;

  /// Thai keywords, matched against the text with whitespace removed
  /// (OCR often splits Thai words).
  final List<String> thai;

  /// Latin keywords, matched as whole words only ("bay" must not match
  /// "bayside", "k+" must not match "5k+").
  final List<RegExp> latin;

  bool matches(String text, String compact) =>
      thai.any(compact.contains) || latin.any((r) => r.hasMatch(text));
}

class SlipPartyExtractor {
  SlipPartyExtractor._();

  static final _banks = <_Bank>[
    _Bank('KBank',
        thai: ['กสิกร'],
        latin: ['kasikorn(?:bank)?', 'kbank', r'k\s*plus', 'kplus']),
    _Bank('SCB',
        thai: ['ไทยพาณิชย์'], latin: ['scb', r'scb\s*easy', 'siam commercial']),
    _Bank('Krungthai',
        thai: ['กรุงไทย'], latin: ['krungthai', r'krung\s*thai', 'ktb']),
    _Bank('Bangkok Bank',
        thai: ['ธนาคารกรุงเทพ', 'ธ.กรุงเทพ'],
        latin: [r'bangkok\s*bank', 'bualuang', 'bbl']),
    _Bank('Krungsri', thai: ['กรุงศรี'], latin: ['krungsri', 'bay']),
    _Bank('TTB',
        thai: ['ทหารไทยธนชาต', 'ทีทีบี'], latin: ['ttb', 'tmbthanachart']),
    _Bank('GSB',
        thai: ['ออมสิน'], latin: ['gsb', 'mymo', r'government\s*savings']),
    _Bank('BAAC', thai: ['ธ.ก.ส', 'เพื่อการเกษตร'], latin: ['baac']),
    _Bank('CIMB', thai: ['ซีไอเอ็มบี'], latin: ['cimb']),
    _Bank('UOB', thai: ['ยูโอบี'], latin: ['uob']),
    _Bank('KKP', thai: ['เกียรตินาคิน'], latin: ['kkp']),
    _Bank('TISCO', thai: ['ทิสโก้'], latin: ['tisco']),
    _Bank('LH Bank', thai: ['แลนด์แอนด์เฮ้าส์'], latin: [r'lh\s*bank']),
    _Bank('GHB', thai: ['อาคารสงเคราะห์'], latin: ['ghb']),
    _Bank('ICBC', thai: ['ไอซีบีซี'], latin: ['icbc']),
    _Bank('TrueMoney',
        thai: ['ทรูมันนี่', 'ทรูมันนี'], latin: [r'true\s*money']),
    _Bank('LINE Pay', thai: ['ไลน์เพย์'], latin: [r'line\s*pay']),
    _Bank('ShopeePay', latin: [r'shopee\s*pay', 'airpay']),
    _Bank('PaoTang', thai: ['เป๋าตัง'], latin: ['paotang']),
    _Bank('Dime', latin: ['dime!']),
    _Bank('Rabbit', thai: ['แรบบิท'], latin: [r'rabbit(?:\s*line\s*pay)?']),
    _Bank('PromptPay', thai: ['พร้อมเพย์'], latin: ['promptpay']),
  ];

  /// Names offered to the UI and the planner.
  static List<String> get bankNames => [for (final b in _banks) b.name];

  static final _from = RegExp(
      r'^(?:จาก|ผู้โอน|ผู้ส่ง|from|sender|payer)(?=[\s:：]|$)[:：\s]*(.*)$',
      caseSensitive: false);
  static final _to = RegExp(
      r'^(?:ไปยัง|โอนถึง|ถึง|ผู้รับ|to|recipient|payee|beneficiary)(?=[\s:：]|$)[:：\s]*(.*)$',
      caseSensitive: false);
  static final _incoming = RegExp(
      r'(ได้รับเงิน|รับโอนเงิน|เงินเข้า|money received|payment received|transfer received)',
      caseSensitive: false);
  static final _accountDigits = RegExp(r'[xX\*\-\d]{6,}');
  static final _name = RegExp(
      r'^(?:นาย|นางสาว|นาง|น\.ส\.|คุณ|mr\.?|mrs\.?|ms\.?|miss)\s*',
      caseSensitive: false);

  /// Lines that are labels or values of something other than a person.
  static final _notAName = RegExp(
      r'จำนวน|ค่าธรรมเนียม|เลขที่|รหัส|วันที่|เวลา|บาท|บันทึก|โอนเงิน|สำเร็จ|ธนาคาร|ธ\.|บัญชี|'
      r'amount|fee|reference|ref\b|memo|note|date|time|thb|bank|account|success|complete',
      caseSensitive: false);

  /// Matched against the whitespace-free, lower-case text.
  static final _signatures = <(RegExp, String)>[
    (RegExp('วอลเล็ทไอดี'), 'Rabbit'),
    (RegExp(r'g[-_]?wallet|เบาตง|เป๋าตัง|ช่วยไทย'), 'PaoTang'),
    (RegExp(r'dime!|โดยธ\.?เกียรตินาคิน'), 'Dime'),
  ];

  /// A line that identifies an account or wallet rather than a person:
  /// masked numbers (xxx-x-x0597-x, *** 2488, 004-****-336) or plain ids.
  static final _accountLine = RegExp(
      r'(?:[xX*]{2,}[\s\-xX*]*\d{2,})|(?:\d{2,}[\s\-]*[xX*]{2,})|^\(?\d{9,}\)?$|^[A-Z]\d{6,}');

  static final _partyNoise = RegExp(
      r'สำเร็จ|รายการ|^make$|^pay$|^k\+$|ช่วยไทย|^g\s*wallet|เป๋าตังเปย์|พร้อมเพย์'
      r'|^จากวอลเล็ท|ทรูมันนี่|อาหาร|^\d|^\(',
      caseSensitive: false);

  static final _kbankRef = RegExp(
      r'(?<![A-Za-z0-9])0\d{8,9}[A-Za-z][A-Za-z0-9]{9,10}(?![A-Za-z0-9])');

  static String _cleanName(String line) => line
      // Digits and symbols are logo / masking noise glued to the name.
      .replaceAll(RegExp(r'[0-9๐-๙*_|~^\[\]{}()<>=+\\/:;"`!?#@·•]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceFirst(_name, '')
      .trim();

  static bool _nameLike(String line) =>
      !_accountLine.hasMatch(line) &&
      !RegExp(r'\d').hasMatch(line) &&
      !_notAName.hasMatch(line) &&
      !_partyNoise.hasMatch(line) &&
      !_from.hasMatch(line) &&
      !_to.hasMatch(line) &&
      detectBank(line) == null &&
      RegExp(r'[A-Za-zก-๙]{2,}').hasMatch(line);

  /// Slips without "from/to" labels list the sender block first and the
  /// recipient block second, each a name followed by a bank or an account.
  static List<String> _positionalParties(List<String> lines) {
    final names = <String>[];
    for (var i = 0; i < lines.length; i++) {
      if (!_accountLine.hasMatch(lines[i])) continue;
      var j = i - 1;
      // Skip a bank line between the name and the number (ธ.กสิกรไทย).
      while (j >= 0 && detectBank(lines[j]) != null && j >= i - 2) {
        j--;
      }
      final block = <String>[];
      while (j >= 0 && block.length < 2 && _nameLike(lines[j])) {
        block.insert(0, lines[j]);
        j--;
      }
      if (block.isEmpty) continue;
      names.add(_cleanName(block.join(' ')));
      if (names.length == 2) break;
    }
    return names;
  }

  /// Tesseract often returns "ำ" as nikhahit + sara aa.
  static String _normalize(String text) =>
      text.replaceAll(RegExp(r'ํ\s?า'), 'ำ');

  static String _compact(String text) =>
      text.toLowerCase().replaceAll(RegExp(r'\s+'), '');

  static String? detectBank(String text) {
    final lower = text.toLowerCase();
    final compact = _compact(text);
    for (final b in _banks) {
      if (b.matches(lower, compact)) return b.name;
    }
    return null;
  }

  static String? _suffix(String text) {
    final m = _accountDigits.firstMatch(text);
    if (m == null) return null;
    final digits = m.group(0)!.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 3) return null;
    return digits.substring(digits.length > 4 ? digits.length - 4 : 0);
  }

  /// Which bank's app produced the slip. Only the header (first lines,
  /// before any "from/to" block) is trusted: the body names the other
  /// party's bank, which is not the user's. PromptPay is a rail, never the
  /// issuer.
  static String? detectIssuer(String raw) {
    final text = _normalize(raw);
    // Some apps print a fixed field or footer that identifies them better
    // than the header (a Rabbit top-up slip is titled "via K PLUS").
    final compact = _compact(text);
    for (final (cue, bank) in _signatures) {
      if (cue.hasMatch(compact)) return bank;
    }
    final lines = text
        .split(RegExp(r'[\r\n]+'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    // A screenshot starts with the phone's status bar (clock, signal,
    // battery); those lines must not push the slip's header out of reach.
    for (final line in lines.where((l) => !isPhoneChrome(l)).take(6)) {
      if (_from.hasMatch(line) || _to.hasMatch(line)) break;
      final bank = detectBank(line);
      if (bank != null && bank != 'PromptPay') return bank;
    }
    // K PLUS / MAKE print a 20-character reference (digits then letters)
    // even when OCR loses the header logo.
    if (_kbankRef.hasMatch(text)) return 'KBank';
    return null;
  }

  /// Status or navigation bar text in a screenshot: a clock, network and
  /// battery readings, and icons read as stray symbols. No letters of a
  /// word, so a slip line is never mistaken for it.
  static bool isPhoneChrome(String line) {
    final rest = line
        .replaceAll(_chromeToken, ' ')
        .replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');
    return rest.isEmpty;
  }

  static final _chromeToken = RegExp(
      r'\b\d{1,2}[:.]\d{2}\b|\b\d{1,3}\s*%|\b(?:[45]G\+?|LTE\+?|VoLTE\d?|Vo\d?|'
      r'H\+|NR|5G\s*UC|Wi-?Fi|[A-Za-z])\b',
      caseSensitive: false);

  static SlipParties extract(String raw) {
    final text = _normalize(raw);
    final lines = text
        .split(RegExp(r'[\r\n]+'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    String? sender, recipient, sourceBank, destBank, sSuffix, rSuffix;

    for (var i = 0; i < lines.length; i++) {
      final isFrom = _from.firstMatch(lines[i]);
      final isTo = isFrom == null ? _to.firstMatch(lines[i]) : null;
      final match = isFrom ?? isTo;
      if (match == null) continue;
      // The block is the label's own remainder plus the next three lines,
      // stopping at the next from/to label.
      final block = [
        if ((match.group(1) ?? '').isNotEmpty) match.group(1)!,
        ...lines.skip(i + 1).take(3),
      ];
      String? name;
      String? bank;
      String? suffix;
      for (final line in block) {
        if (_from.hasMatch(line) || _to.hasMatch(line)) break;
        final lineBank = detectBank(line);
        bank ??= lineBank;
        suffix ??= _suffix(line);
        if (name == null &&
            lineBank == null &&
            !_accountDigits.hasMatch(line) &&
            !RegExp(r'\d').hasMatch(line) &&
            !_notAName.hasMatch(line) &&
            RegExp(r'[A-Za-zก-๙]{2,}').hasMatch(line)) {
          name = _cleanName(line);
        }
      }
      if (isFrom != null) {
        sender ??= name;
        sourceBank ??= bank;
        sSuffix ??= suffix;
      } else {
        recipient ??= name;
        destBank ??= bank;
        rSuffix ??= suffix;
      }
    }

    if (sender == null && recipient == null) {
      final names = _positionalParties(lines);
      if (names.isNotEmpty) sender = names.first;
      if (names.length > 1) recipient = names[1];
    }

    final bool? incoming = _incoming.hasMatch(text) ? true : null;
    return SlipParties(
      sender: sender,
      recipient: recipient,
      sourceBank: sourceBank,
      destinationBank: destBank,
      incoming: incoming,
      senderAccountSuffix: sSuffix,
      recipientAccountSuffix: rSuffix,
      issuerBank: detectIssuer(text),
    );
  }
}
