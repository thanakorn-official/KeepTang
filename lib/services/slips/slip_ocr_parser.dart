import 'dart:math' as math;

class SlipOcrResult {
  const SlipOcrResult({
    this.title,
    this.amount,
    this.date,
    this.hasTime = false,
    this.transactionNumber,
    this.looksLikeTransferSlip = false,
    this.hasSlipHint = false,
    this.referenceConfidence = 0,
    this.timestampConfidence = 0,
    this.rawText,
    this.partialDate,
  });

  final String? title;
  final double? amount;
  final DateTime? date;
  final bool hasTime;
  final String? transactionNumber;
  final bool looksLikeTransferSlip;
  final bool hasSlipHint;
  final int referenceConfidence;
  final int timestampConfidence;

  /// The text this was read from (kept in memory only, never logged);
  /// used to look for receipt line items.
  final String? rawText;

  /// Day, year and time of a date line whose month OCR could not read
  /// ("31 4.A. 2569 11:39"); only set when [date] is null.
  final SlipPartialDate? partialDate;

  String? get referenceNumber => transactionNumber;
  bool get hasTruncatedReference => transactionNumber?.endsWith('…') ?? false;
}

/// What is left of a slip's date line when its month is unreadable.
class SlipPartialDate {
  const SlipPartialDate(
      {this.day, this.year, required this.hour, required this.minute});
  final int? day;

  /// Gregorian year.
  final int? year;
  final int hour;
  final int minute;
}

class SlipOcrParser {
  static SlipOcrResult merge(SlipOcrResult primary, SlipOcrResult fallback) {
    // A complete timestamp takes priority. Keep the date and time together.
    final dateSource = fallback.date != null &&
            (primary.date == null ||
                (fallback.hasTime && !primary.hasTime) ||
                (fallback.hasTime == primary.hasTime &&
                    fallback.timestampConfidence > primary.timestampConfidence))
        ? fallback
        : primary;
    final primaryNumber = primary.referenceNumber;
    final fallbackNumber = fallback.referenceNumber;
    final completesVisiblePrefix = primary.hasTruncatedReference &&
        fallbackNumber != null &&
        !fallback.hasTruncatedReference &&
        fallbackNumber.toLowerCase().startsWith(primaryNumber!
            .substring(0, primaryNumber.length - 1)
            .toLowerCase());
    final referenceSource = fallbackNumber != null &&
            (primaryNumber == null ||
                fallback.referenceConfidence > primary.referenceConfidence ||
                (fallback.referenceConfidence == primary.referenceConfidence &&
                    completesVisiblePrefix))
        ? fallback
        : primary;

    return withReferenceDate(SlipOcrResult(
      title: primary.title ?? fallback.title,
      amount: primary.amount ?? fallback.amount,
      date: dateSource.date,
      hasTime: dateSource.hasTime,
      timestampConfidence: dateSource.timestampConfidence,
      transactionNumber: referenceSource.referenceNumber,
      referenceConfidence: referenceSource.referenceConfidence,
      looksLikeTransferSlip:
          primary.looksLikeTransferSlip || fallback.looksLikeTransferSlip,
      hasSlipHint: primary.hasSlipHint || fallback.hasSlipHint,
      rawText: (fallback.rawText?.length ?? 0) > (primary.rawText?.length ?? 0)
          ? fallback.rawText
          : primary.rawText,
      partialDate: primary.partialDate ?? fallback.partialDate,
    ));
  }

  static final _amountPattern =
      RegExp(r'(?<!\d)(?:\d{1,3}(?:,\d{3})+|\d+)(?:\.\d{1,2})?(?!\d)');
  static const _clockPeriod =
      r'(?:[ap]\.?\s*m\.?(?![A-Za-z])|นาฬิกา|น\s*\.?(?![\u0E00-\u0E7F]))';
  static const _clockQualifier = '(?:\\s*($_clockPeriod))?';
  static final _timePattern = RegExp(
    r'(?<![+\d:])(\d{1,2})\s*:\s*(\d{2})(?:\s*:\s*(\d{2}))?'
    '$_clockQualifier'
    r'(?![\d:])',
    caseSensitive: false,
  );
  static final _dottedTimePattern = RegExp(
    r'(?<![\d.,])(\d{1,2})\s*\.\s*(\d{2})(?:\s*\.\s*(\d{2}))?'
    '$_clockQualifier'
    r'(?![\d.])',
    caseSensitive: false,
  );
  static final _amountCue = RegExp(
      r'\b(?:amount|total)\b|\btransfer(?=\s*(?:[:=]|\d))|ยอดเงิน|จำนวนเงิน|ยอดโอน|ยอดรวม|จำนวน',
      caseSensitive: false);
  static final _paidAmountCue = RegExp(r'จำนวน\s*เงิน\s*ที่\s*ชำระ');
  static final _bahtCurrencyCue = RegExp(
    r'\bTHB\b|\bbaht\b|฿|บาท',
    caseSensitive: false,
  );
  static final _nonAmountCue = RegExp(
    r'\bbalance\b|\bfee\b|\breference\b|\bref\b|ยอด\s*(?:เงิน\s*)?คง\s*เหลือ|ค่าธรรมเนียม|เลขอ้างอิง',
    caseSensitive: false,
  );
  // OCR may insert spaces even inside a Thai word or split off a vowel mark.
  static const _thaiReferencePrefix =
      r'(?:หมาย\s*เลข|เลข(?:\s*ท\s*ี\s*่?)?|ร\s*ห\s*ั?\s*ส)\s*';
  static const _thaiReferenceWord = r'อ\s*้?\s*า\s*ง\s*อ\s*ิ?\s*ง';
  static const _thaiTransactionScope =
      r'(?:ของ\s*)?(?:(?:การ\s*)?(?:ทำ\s*)?ราย\s*การ(?:\s*โอน(?:\s*เงิน)?)?'
      r'|(?:การ\s*)?โอน(?:\s*เงิน)?|(?:การ\s*ทำ\s*)?ธุร\s*กรรม|ส\s*ลิป)';
  static const _englishReferenceWord = r'ref(?:\s*er\s*ence)?';
  static const _englishIdWord = r'(?:number|n\s*o|id|code)';
  static const _englishTransactionWord =
      r'(?:trans\s*ac\s*tion|trans\s*fer|trans|txn|trn)';
  static final _specificReferenceCue = RegExp(
    '\\b$_englishTransactionWord\\s*\\.?\\s*'
    '(?:$_englishReferenceWord(?:\\s*\\.?\\s*$_englishIdWord)?|$_englishIdWord)\\b'
    r'|\b(?:transaction|transfer)\b(?=\s*#)'
    r'|\btransaction\b(?=\s*:)'
    '|$_thaiReferencePrefix(?:$_thaiReferenceWord\\s*)?$_thaiTransactionScope',
    caseSensitive: false,
  );
  static final _transactionNumberCue = RegExp(
    '${_specificReferenceCue.pattern}|'
    '\\b$_englishReferenceWord\\b(?!\\s*[-_/])(?:\\s*\\.?\\s*$_englishIdWord\\b)?'
    r'|\bRRN\b(?!\s*[-_/])'
    '|$_thaiReferencePrefix$_thaiReferenceWord(?:\\s*ที่)?',
    caseSensitive: false,
  );
  static final _explicitReferenceCue = RegExp(
    '$_thaiReferencePrefix$_thaiReferenceWord|\\bRRN\\b',
    caseSensitive: false,
  );
  static final _truncatedReference = RegExp(r'\s*(?:\.{2,}|…+)\s*$');
  static final _referencePrefix = RegExp(r'^[\s.:：#=|()–—-]+');
  static final _referenceValuePrefix = RegExp(r'^[.:#=(| ]+');
  static final _numberedReference = RegExp(r'^\d{1,2}\s*[:：=#]');
  static final _referenceToken =
      RegExp(r'^[A-Z0-9_/-]+$', caseSensitive: false);
  static final _referenceSeparator = RegExp(r'[_/-]');
  static final _referenceSpacing = RegExp(r'[\s\u200B\u2060\uFEFF]+');
  static final _nonTransactionIdCue = RegExp(
    r'^(?:account|acct|tax|invoice|order|customer|biller|merchant)(?=$|[\s.:#=])'
    r'|^(?:เลข\s*(?:ที่\s*)?บัญชี|บัญชี|ภาษี|เลขประจำตัว|(?:g\s*[-–]?\s*)?wallet\s*id|วอล\s*เล็?ท\s*ไอดี)',
    caseSensitive: false,
  );
  static final _referenceNeighborCue = RegExp(
    '${_nonTransactionIdCue.pattern}|'
    r'^(?:fee|date|time|amount|total|from|to)(?=$|[\s.:#=])'
    r'|^(?:จำนวนเงิน|ค่าธรรมเนียม|วันที่|เวลา|ยอดเงิน)',
    caseSensitive: false,
  );
  static final _referenceValueSuffix = RegExp(r'[,;)](?=\s|$)|[|•]');
  static final _accountOrTaxNumber = RegExp(
    r'^(?:\d{3}-\d-\d{5}-\d|\d-\d{4}-\d{5}-\d{2}-\d)$',
  );
  static final _commonAccountOrTaxLength = RegExp(r'^(?:\d{10}|\d{13})$');
  static final _maskedAccountNumber = RegExp(r'^[Xx0-9_/-]+$');
  static final _transactionNumberValue = RegExp(
    r'^[A-Z0-9][A-Z0-9_/-]{4,58}[A-Z0-9]$',
    caseSensitive: false,
  );
  static final _referenceDigit = RegExp(r'\d');
  static final _referenceLetters = RegExp(r'[A-Za-z]');
  static final _onlyReferenceDigits = RegExp(r'^\d+$');
  static final _longUnlabeledReference =
      RegExp(r'^[A-Z0-9][A-Z0-9-]{14,}[A-Z0-9]$');
  static final _transferSlipCue = RegExp(
    r'\b(?:(?:transfer|payment|transaction)\s+'
    r'(?:successful(?:ly)?|success|complete(?:d)?|confirmation)'
    r'|(?:successful|completed)\s+(?:transfer|payment)'
    r'|(?:bank\s+)?transfer\s+receipt)\b'
    r'|โอน\s*(?:เงิน\s*)?สำเร็จ|ชำระ\s*เงิน\s*สำเร็จ|(?:ทำ\s*)?รายการ\s*สำเร็จ'
    r'|สลิป\s*โอน\s*เงิน|หลักฐาน\s*การ\s*โอน'
    r'|จ่าย\s*บิล\s*สำเร็จ|เติม\s*เงิน\s*สำเร็จ|เติม\s*เงิน\s*ผ่าน'
    r'|ตรวจ\s*สอบ\s*สลิป|เลข\s*ที่\s*สลิป',
    caseSensitive: false,
  );
  static final _bankCue = RegExp(
    r'\b(?:kbank|kasikorn(?:bank)?|scb|krung\s?thai|krung\s?sri|ttb|promptpay'
    r'|bangkok bank|government savings bank)\b'
    r'|ธนาคาร|พร้อม\s*เพย์|กสิกร\s*ไทย|ไทย\s*พาณิชย์|กรุง\s*ศรี|กรุง\s*ไทย',
    caseSensitive: false,
  );
  static final _walletSlipCue = RegExp(
    r'\b(?:true\s*money|paotang(?:\s*pay)?|k\s*plus|dime|rabbit)\b'
    r'|ทรู\s*มันนี่|เป๋า\s*ตัง|วอล\s*เล็ท',
    caseSensitive: false,
  );
  static final _transferPartiesCue = RegExp(
    r'\b(?:sender|recipient|beneficiary|payer|payee)\b'
    r'|ผู้\s*โอน|ผู้\s*รับ\s*(?:โอน|เงิน)|บัญชี\s*(?:ต้นทาง|ปลายทาง)',
    caseSensitive: false,
  );
  static final _descriptionLabel = RegExp(
    r'^(?:transaction (?:name|description)|payment for'
    r'|description|memo|notes?|remark|purpose)\b'
    r'|^(?:ชื่อ\s*รายการ|รายละเอียด(?:\s*(?:รายการ|การ\s*โอน))?'
    r'|วัตถุประสงค์|บันทึก(?:\s*ช่วย\s*จำ)?|หมาย\s*เหตุ)',
    caseSensitive: false,
  );
  static final _merchantLabel = RegExp(
    r"^(?:merchant(?:['’]s)?(?: name)?|shop name|biller(?: name)?)\b"
    r'|^(?:(?:ชื่อ\s*)?(?:ร้าน\s*ค้า|ผู้\s*ให้\s*บริการ))',
    caseSensitive: false,
  );
  static final _recipientLabel = RegExp(
    r"^(?:(?:recipient|beneficiary|payee)(?:['’]s)?(?: name)?"
    r'|transferred to|paid to|to)\b'
    r'|^(?:(?:ชื่อ\s*)?ผู้\s*รับ(?:\s*(?:โอน|เงิน))?|บัญชี\s*ปลายทาง'
    r'|โอน\s*ถึง|ไป\s*ยัง|ถึง)',
    caseSensitive: false,
  );
  static final _senderLabel = RegExp(
    r"^(?:(?:sender|payer)(?:['’]s)?(?: name)?|received from|from)\b"
    r'|^(?:(?:ชื่อ\s*)?ผู้\s*โอน|บัญชี\s*ต้นทาง|รับ\s*เงิน\s*จาก|โอน\s*จาก|จาก)',
    caseSensitive: false,
  );
  static final _incomingCue = RegExp(
    r'^(?:money received|(?:payment|transfer) received|received from)\b'
    r'|^(?:ได้รับ\s*เงิน|รับ\s*โอน\s*เงิน\s*สำเร็จ|รับ\s*เงิน\s*จาก)',
    caseSensitive: false,
  );
  static final _namedParty = RegExp(
    r'^(?:(?:mr|mrs|ms|miss)(?:\.\s*|\s+)'
    r'|(?:นาย|นางสาว|นาง|น\s*\.\s*ส\s*\.|คุณ|บริษัท|บจก\.|หจก\.)\s*)',
    caseSensitive: false,
  );
  static final _bankNameOnly = RegExp(
    r'^(?:(?:ธนาคาร\s*|ธ\.\s*)?(?:กสิกร\s*ไทย|ไทย\s*พาณิชย์|กรุงเทพ|กรุง\s*ไทย'
    r'|กรุง\s*ศรี(?:อยุธยา)?|ทหาร\s*ไทย\s*ธนชาต|ออมสิน)|พร้อม\s*เพย์|k\+|k plus|kbank'
    r'|kasikorn(?:\s?bank)?|scb(?: easy)?|siam commercial bank|krung\s?thai(?: bank)?'
    r'|krung\s?sri|ttb(?: touch)?|promptpay|bangkok bank|government savings bank)'
    r'(?:\s+pcl\.?)?$',
    caseSensitive: false,
  );
  static final _titleMetadata = RegExp(
    r'^(?:(?:amount|total|balance|fee|date|time|account(?:\s+(?:no|number))?'
    r'|tax id|id|payment method)\b\s*(?=[:：#=\d]|$)'
    r'|(?:scan (?:qr|to)|verify (?:this|the))\b'
    r'|(?:ยอดเงิน|จำนวนเงิน|ค่าธรรมเนียม|ยอดคงเหลือ|วันที่|เวลา|เลขบัญชี'
    r'|หมายเลขบัญชี|เลขประจำตัวผู้เสียภาษี|สแกนคิวอาร์|พร้อมเพย์(?=\s*[:：\d])))',
    caseSensitive: false,
  );
  static final _titleSeparators = RegExp(r'^[\s:：=|–—-]+');
  static final _titleNamePrefix = RegExp(
    r'^(?:name|account name|ชื่อ|ชื่อบัญชี)\s*[:：=]\s*',
    caseSensitive: false,
  );
  static final _titleWhitespace = RegExp(r'\s+');
  static final _maskedAccountEnd = RegExp(
    r'(?:^|\s+)(?=[xX*×•\d -]*[xX*×•][xX*×•\d -]*$)'
    r'[xX*×•\d][xX*×•\d -]{4,}$',
  );
  static final _titleLetters = RegExp(r'[A-Za-zก-ฮ]');
  static final _amountOnly = RegExp(
    r'^(?:฿|THB\s*)?[\d,.\s]+(?:บาท|THB|baht|฿)?$',
    caseSensitive: false,
  );
  static final _compactCode =
      RegExp(r'^(?=[A-Za-z0-9_/-]*\d{4})[A-Za-z0-9_/-]{8,}$');
  static final _placeholderTitle = RegExp(
    r'^(?:n/?a|none|null|transfer|payment|thb|baht|บาท|ไม่มี|ไม่ระบุ|โอนเงิน|ชำระเงิน)$',
    caseSensitive: false,
  );
  static final _titleTrailingField = RegExp(
    r'\s+(?:account(?:\s+(?:no|number))?|amount|fee|ref(?:erence)?|เลขบัญชี'
    r'|จำนวนเงิน|เลขอ้างอิง)\s*[:：=]',
    caseSensitive: false,
  );
  static const _yearEra =
      r'พ\s*\.?\s*ศ\s*\.?|ค\s*\.?\s*ศ\s*\.?|B\.?\s*E\.?|A\.?\s*D\.?|C\.?\s*E\.?';
  static const _namedDateGap = r'[\s,./-]*';
  static const _dayOrdinal = r'(?:st|nd|rd|th)?';
  static const _namedYear = r'(\d{4}|\d{2})(?!\d|\s*[:.]\s*\d)';
  static const _namedYearPrefix =
      "$_namedDateGap(?:ปี\\s*)?(?:($_yearEra)\\s*)?['’]?";
  static const _monthFirstYearPrefix =
      "[\\s,./-]+(?:ปี\\s*)?(?:($_yearEra)\\s*)?['’]?";
  static final _datePattern = RegExp(
    r'(?<![A-Za-z\d])(\d{1,4})\s*([./-])\s*(\d{1,2})\s*[./-]\s*'
    '(?:($_yearEra)\\s*)?'
    r'(\d{2,4})(?!\d)',
    caseSensitive: false,
  );
  static final _monthTokens = _monthNumbers.keys.map(_monthPattern).join('|');
  static final _englishMonthTokens = _monthNumbers.keys
      .where((month) => month.codeUnitAt(0) < 0x0E00)
      .map(_monthPattern)
      .join('|');
  static final _dayFirstDateHead = r'(?<![A-Za-z\d])(\d{1,2})'
      '$_dayOrdinal$_namedDateGap(?:เดือน\\s*)?($_monthTokens)';
  static final _monthFirstDateHead =
      '\\b($_englishMonthTokens)$_namedDateGap(\\d{1,2})(?!\\d)$_dayOrdinal';
  static final _textDatePattern = RegExp(
    '$_dayFirstDateHead$_namedYearPrefix$_namedYear',
    caseSensitive: false,
  );
  static final _monthFirstDatePattern = RegExp(
    '$_monthFirstDateHead$_monthFirstYearPrefix$_namedYear',
    caseSensitive: false,
  );
  static final _yearFirstNamedDatePattern = RegExp(
    r'(?<![A-Za-z\d])(\d{4})'
    '$_namedDateGap($_monthTokens)$_namedDateGap(\\d{1,2})$_dayOrdinal'
    r'(?!\d|\s*[:.]\s*\d)',
    caseSensitive: false,
  );
  static final _splitDateHead = RegExp(
    '(?:$_dayFirstDateHead|$_monthFirstDateHead)$_namedYearPrefix\$'
    r'|(?<![A-Za-z\d])\d{1,2}\s*[./-]\s*\d{1,2}\s*[./-]$',
    caseSensitive: false,
  );
  static final _splitDateYear = RegExp(
    '^$_namedYearPrefix$_namedYear',
    caseSensitive: false,
  );
  static final _transactionDateCue = RegExp(
    r'\b(?:transaction|transfer|payment)\s+(?:date|timestamp)\b'
    r'|\bdate\s+of\s+(?:transaction|transfer|payment)\b'
    r'|\b(?:paid|transferred)\s+on\b'
    r'|วัน\s*(?:ที่|เวลา)?\s*(?:ที่\s*)?(?:(?:ทำ\s*)?รายการ|(?:การ\s*)?โอน|ชำระ\s*เงิน)'
    r'|(?:ทำ\s*รายการ|โอน(?:\s*เงิน)?|ชำระ\s*เงิน)\s*เมื่อ',
    caseSensitive: false,
  );
  static final _dateCue = RegExp(
    r'\bdate\b|วัน\s*(?:ที่|เวลา)',
    caseSensitive: false,
  );
  static final _transactionClockCue = RegExp(
    r'\b(?:transaction|transfer|payment)\s+time\b'
    r'|\btime\s+of\s+(?:transaction|transfer|payment)\b'
    r'|เว\s*ลา\s*(?:(?:ทำ\s*)?รายการ|(?:การ\s*)?โอน|ชำระ\s*เงิน)',
    caseSensitive: false,
  );
  static final _clockCue = RegExp(
    r'\btime\b|เว\s*ลา|นาฬิกา',
    caseSensitive: false,
  );
  static final _nonTransactionDateCue = RegExp(
    r'\b(?:expiry|expires|expiration|valid\s+until|due\s+date|birthday|'
    r'printed|statement\s+date|generated(?:\s+at)?)\b'
    r'|(?:วัน\s*(?:ที่)?\s*|เวลา\s*)?(?:หมด\s*อายุ|ครบ\s*กำหนด)'
    r'|วัน\s*เกิด|วัน\s*ที่\s*(?:พิมพ์|ออก\s*เอกสาร|บันทึก\s*ภาพ)',
    caseSensitive: false,
  );
  static final _ignoredTimestampCue = RegExp(
    '${_nonTransactionDateCue.pattern}|${_transactionNumberCue.pattern}|'
    r'\b(?:fee|balance|amount|total|account|tax\s+id)\b'
    r'|ค่าธรรมเนียม|ยอดคงเหลือ|จำนวนเงิน|ยอดเงิน|เลขบัญชี',
    caseSensitive: false,
  );
  static final _dateFieldCue = RegExp(
    '${_transactionDateCue.pattern}|${_ignoredTimestampCue.pattern}|${_dateCue.pattern}',
    caseSensitive: false,
  );
  static const _monthNumbers = <String, int>{
    'jan': 1,
    'january': 1,
    'มค': 1,
    'มกราคม': 1,
    'feb': 2,
    'february': 2,
    'กพ': 2,
    'กุมภาพันธ์': 2,
    'mar': 3,
    'march': 3,
    'มีค': 3,
    'มีนาคม': 3,
    'apr': 4,
    'april': 4,
    'เมย': 4,
    'เมษายน': 4,
    'may': 5,
    'พค': 5,
    'พฤษภาคม': 5,
    'jun': 6,
    'june': 6,
    'มิย': 6,
    'มิถุนายน': 6,
    'jul': 7,
    'july': 7,
    'กค': 7,
    'กรกฎาคม': 7,
    'aug': 8,
    'august': 8,
    'สค': 8,
    'สิงหาคม': 8,
    'sep': 9,
    'sept': 9,
    'september': 9,
    'กย': 9,
    'กันยายน': 9,
    'oct': 10,
    'october': 10,
    'ตค': 10,
    'ตุลาคม': 10,
    'nov': 11,
    'november': 11,
    'พย': 11,
    'พฤศจิกายน': 11,
    'dec': 12,
    'december': 12,
    'ธค': 12,
    'ธันวาคม': 12,
  };

  static SlipOcrResult parse(String text) {
    final titleLines = text
        .split(RegExp(r'[\r\n]+'))
        .map((line) => line
            .replaceAll('\u200B', '')
            .replaceAll('\u0E4D\u0E32', 'ำ')
            .trim())
        .where((line) => line.isNotEmpty)
        .toList();
    final lines =
        titleLines.map(_normalizeDigits).map(repairGarbledMonth).toList();

    final amount = _findAmount(lines);
    final order = _stockOrder(lines);
    final timestamp =
        order?.timestamp ?? _findTimestamp(_joinSplitDateLines(lines));
    final date = timestamp?.date;
    if (order != null) {
      return SlipOcrResult(
        title: order.title,
        amount: amount,
        date: date,
        hasTime: timestamp?.hasTime ?? false,
        transactionNumber: order.reference,
        referenceConfidence: order.reference == null ? 0 : 4,
        timestampConfidence: timestamp?.confidence ?? 0,
        rawText: text,
        hasSlipHint: true,
        looksLikeTransferSlip: amount != null,
      );
    }
    final hasTransferConfirmation = lines.any(_transferSlipCue.hasMatch);
    // A screen that lists several balances ("฿ 2,000.00" per account, such
    // as this app's own account list) is not a slip, even though it names
    // banks and shows amounts. Slips print one amount (plus a fee) in baht
    // and say the transfer succeeded.
    if (!hasTransferConfirmation &&
        lines.where(_listedBalance.hasMatch).length >= 3) {
      return SlipOcrResult(amount: amount, date: date, rawText: text);
    }
    final hasBankName = lines.any(_bankCue.hasMatch);
    final hasWalletName = lines.any(_walletSlipCue.hasMatch);
    final labeledReference = _findTransactionNumber(lines);
    // A K PLUS code carries its own date and time, so a well-formed one is
    // trusted over a labelled value that is not of that shape (a neighbouring
    // wallet number, for example).
    final bankCode = _findBankCode(lines);
    final reference = bankCode ??
        labeledReference?.value ??
        (amount != null &&
                date != null &&
                (hasTransferConfirmation || hasBankName)
            ? _findUnlabeledReference(lines)
            : null);
    final hasWalletDetails =
        labeledReference != null && timestamp?.hasTime == true && hasWalletName;
    final hasBankTransferDetails = reference != null &&
        hasBankName &&
        lines.any(_transferPartiesCue.hasMatch);

    return withReferenceDate(SlipOcrResult(
      title: _findTitle(
        titleLines
            .map((line) => line.replaceAll(_titleWhitespace, ' '))
            .toList(),
        isTransfer: hasTransferConfirmation ||
            hasBankTransferDetails ||
            (hasBankName && amount != null && date != null),
      ),
      amount: amount,
      date: date,
      hasTime: timestamp?.hasTime ?? false,
      transactionNumber: reference == null ? null : repairBankCode(reference),
      referenceConfidence: bankCode != null
          ? 5
          : labeledReference?.confidence ?? (reference == null ? 0 : 1),
      timestampConfidence: timestamp?.confidence ?? 0,
      rawText: text,
      hasSlipHint: hasTransferConfirmation || hasBankName || hasWalletName,
      looksLikeTransferSlip: amount != null &&
          ((hasTransferConfirmation && (date != null || reference != null)) ||
              hasBankTransferDetails ||
              hasWalletDetails),
      partialDate: date == null ? findPartialDate(lines) : null,
    ));
  }

  static final _stockBuyCue = RegExp(r'(?:^|\s)ซื้อ\s+([A-Z][A-Z.]{0,5})\b');
  static final _orderNumberCue = RegExp(r'เลข\s*ที่\s*คำ\s*สั่ง\s*[:：]?\s*');
  static final _orderDateCue = RegExp(r'วัน\s*ที่\s*ส่ง\s*คำ\s*สั่ง');

  /// A broker order confirmation (Dime! "ซื้อ VOO 49.92 THB"): the order
  /// number is the reference (often wrapped onto two lines) and the order
  /// time is printed under its label.
  static ({
    String title,
    String? reference,
    ({DateTime date, bool hasTime, int confidence})? timestamp
  })? _stockOrder(List<String> lines) {
    String? ticker;
    for (final line in lines) {
      ticker ??= _stockBuyCue.firstMatch(line)?.group(1);
    }
    if (ticker == null || !lines.any(_orderNumberCue.hasMatch)) return null;

    String? reference;
    for (var i = 0; i < lines.length; i++) {
      final m = _orderNumberCue.firstMatch(lines[i]);
      if (m == null) continue;
      var value = lines[i].substring(m.end).replaceAll(' ', '');
      if (i + 1 < lines.length &&
          RegExp(r'^\d{3,}$').hasMatch(lines[i + 1].trim())) {
        value += lines[i + 1].trim();
      }
      if (RegExp(r'^[A-Z0-9]{8,}$').hasMatch(value)) reference = value;
      break;
    }

    ({DateTime date, bool hasTime, int confidence})? timestamp;
    for (var i = 0; i < lines.length && timestamp == null; i++) {
      if (!_orderDateCue.hasMatch(lines[i])) continue;
      for (final candidate in lines.skip(i).take(3)) {
        final found = _findTimestamp([candidate]);
        if (found != null && found.hasTime) {
          timestamp = found;
          break;
        }
      }
    }
    return (title: 'ซื้อ $ticker', reference: reference, timestamp: timestamp);
  }

  static String? _findTitle(List<String> lines, {required bool isTransfer}) {
    final incoming = lines.any(_incomingCue.hasMatch);
    final labels = [
      _descriptionLabel,
      _merchantLabel,
      if (incoming) _senderLabel,
      _recipientLabel,
    ];
    for (final label in labels) {
      for (var index = 0; index < lines.length; index++) {
        final match = label.firstMatch(lines[index]);
        if (match == null) continue;
        final inline = lines[index]
            .substring(match.end)
            .replaceFirst(_titleSeparators, '')
            .trim();
        final name = _cleanTitle(inline);
        if (name != null) return name;
        if (inline.isNotEmpty && !_bankNameOnly.hasMatch(inline)) continue;

        // A logo or bank name may appear between a party label and its value.
        for (var next = index + 1;
            next <= index + 2 && next < lines.length;
            next++) {
          final line = lines[next];
          if (_isTitleField(line) || _titleMetadata.hasMatch(line)) break;
          if (_bankNameOnly.hasMatch(line)) continue;
          final nextName = _cleanTitle(line);
          if (nextName != null) return nextName;
          break;
        }
      }
    }

    if (!isTransfer) return null;
    // Some bank slips show the sender and recipient names with no labels.
    // Only use this ordering when both rows clearly look like party names.
    final seen = <String>{};
    final names = lines
        .where(_namedParty.hasMatch)
        .map(_cleanTitle)
        .whereType<String>()
        .where(seen.add)
        .toList();
    if (names.length != 2) return null;
    return incoming ? names.first : names.last;
  }

  static bool _isTitleField(String line) =>
      _descriptionLabel.hasMatch(line) ||
      _merchantLabel.hasMatch(line) ||
      _recipientLabel.hasMatch(line) ||
      _senderLabel.hasMatch(line);

  static String? _cleanTitle(String value) {
    final trailingField = _titleTrailingField.firstMatch(value);
    final beforeMetadata =
        trailingField == null ? value : value.substring(0, trailingField.start);
    final text = beforeMetadata
        .replaceFirst(_titleSeparators, '')
        .replaceFirst(_titleNamePrefix, '')
        .replaceFirst(_maskedAccountEnd, '')
        .replaceAll(_titleWhitespace, ' ')
        .trim();
    if (text.isEmpty ||
        text.length > 100 ||
        !_titleLetters.hasMatch(text) ||
        _isTitleField(text) ||
        _titleMetadata.hasMatch(text) ||
        _transactionNumberCue.hasMatch(text) ||
        _transferSlipCue.hasMatch(text) ||
        _bankNameOnly.hasMatch(text) ||
        _placeholderTitle.hasMatch(text) ||
        _compactCode.hasMatch(text) ||
        _amountOnly.hasMatch(text) ||
        _datePattern.hasMatch(text) ||
        _textDatePattern.matchAsPrefix(text) != null ||
        _monthFirstDatePattern.matchAsPrefix(text) != null ||
        _yearFirstNamedDatePattern.matchAsPrefix(text) != null ||
        _timePattern.hasMatch(text)) {
      return null;
    }
    return text;
  }

  static final _clockAt =
      RegExp(r'(?<![\d:.])(\d{1,2})\s*[:.]\s*(\d{2})(?![\d:])');
  static final _yearBeforeClock = RegExp(r'(?<!\d)(25\d{2}|20\d{2}|\d{2})\s*$');
  static final _dayAtStart = RegExp(r'^\D{0,3}?(\d{1,3})');

  /// A date line whose month is garbled: a day, up to a few unreadable
  /// characters, a year, then the time ("31 4.A. 2569 11:39",
  /// "29 0 0 2568 23:49"). Returns what can be trusted from it.
  static SlipPartialDate? findPartialDate(List<String> lines) {
    for (final line in lines.take(12)) {
      for (final clock in _clockAt.allMatches(line)) {
        final hour = int.parse(clock.group(1)!);
        final minute = int.parse(clock.group(2)!);
        if (hour > 23 || minute > 59) continue;
        final head = line.substring(0, clock.start);
        final y = _yearBeforeClock.firstMatch(head);
        if (y == null) continue;
        final year = _gregorianYear(y.group(1)!);
        if (year == null) continue;
        final before = head.substring(0, y.start);
        if (before.length > 14) continue;
        final d = _dayAtStart.firstMatch(before);
        int? day;
        if (d != null) {
          final digits = d.group(1)!;
          final two =
              int.parse(digits.substring(0, math.min(2, digits.length)));
          day = two >= 1 && two <= 31 ? two : int.parse(digits.substring(0, 1));
          if (day < 1) day = null;
          // The month must be what sits between day and year; nothing at
          // all there means this is not a garbled date line.
          if (before.substring(d.end).trim().isEmpty && digits.length < 3) {
            continue;
          }
        }
        return SlipPartialDate(
            day: day, year: year, hour: hour, minute: minute);
      }
    }
    return null;
  }

  static int? _gregorianYear(String text) {
    final n = int.parse(text);
    if (text.length == 4) {
      if (n >= 2550 && n <= 2600) return n - 543;
      if (n >= 2015 && n <= 2060) return n;
      return null;
    }
    return n >= 58 && n <= 99 ? n + 2500 - 543 : null;
  }

  /// The date printed in a KBank reference: K PLUS codes start with
  /// "0", the year (2010 + YY), the day of the year and the time
  /// (015169082624BTF03550 = 18 Jun 2025 08:26); MAKE references start
  /// with "04", the last digit of the year and the day of the year
  /// (0451975o6369c9d34jJt = 16 Jul 2025, no time).
  static ({DateTime date, bool hasTime})? kbankReferenceDate(String? ref) {
    if (ref == null) return null;
    final kplus = RegExp(
            r'^0(\d{2})(\d{3})(\d{2})(\d{2})\d{2}(?:[A-Za-z]{3}\d{5}|\d{6})$')
        .firstMatch(ref);
    if (kplus != null && _plausibleBankStamp(ref.substring(0, 12))) {
      final date = _fromDayOfYear(
          2010 + int.parse(kplus.group(1)!), int.parse(kplus.group(2)!));
      if (date == null) return null;
      return (
        date: DateTime(date.year, date.month, date.day,
            int.parse(kplus.group(3)!), int.parse(kplus.group(4)!)),
        hasTime: true,
      );
    }
    final make = RegExp(r'^04(\d)(\d{3})[0-9A-Za-z]{14}$').firstMatch(ref);
    if (make != null) {
      final date = _fromDayOfYear(
          2020 + int.parse(make.group(1)!), int.parse(make.group(2)!));
      return date == null ? null : (date: date, hasTime: false);
    }
    return null;
  }

  static DateTime? _fromDayOfYear(int year, int day) {
    if (day < 1 || day > 366) return null;
    final date = DateTime(year).add(Duration(days: day - 1));
    return date.year == year ? date : null;
  }

  /// Fills a missing date (or time) from a KBank reference, using the time
  /// from a garbled date line for MAKE, whose reference has none.
  static SlipOcrResult withReferenceDate(SlipOcrResult r) {
    if (r.date != null && r.hasTime) return r;
    final fromRef = kbankReferenceDate(r.referenceNumber);
    if (fromRef == null) return r;
    final ref = fromRef.date;
    DateTime? date;
    var hasTime = false;
    if (fromRef.hasTime) {
      if (r.date != null && !_sameDay(r.date!, ref)) return r;
      date = ref;
      hasTime = true;
    } else {
      if (r.date != null) return r;
      final p = r.partialDate;
      if (p != null && (p.day == null || p.day == ref.day)) {
        date = DateTime(ref.year, ref.month, ref.day, p.hour, p.minute);
        hasTime = true;
      } else {
        date = ref;
      }
    }
    return SlipOcrResult(
      title: r.title,
      amount: r.amount,
      date: date,
      hasTime: hasTime,
      timestampConfidence: 3,
      transactionNumber: r.transactionNumber,
      referenceConfidence: r.referenceConfidence,
      looksLikeTransferSlip: r.looksLikeTransferSlip,
      hasSlipHint: r.hasSlipHint,
      rawText: r.rawText,
      partialDate: r.partialDate,
    );
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static final _listedBalance =
      RegExp(r'(?:^|\s)-?\s*[B฿]\s?\d[\d,]*(?:\.\d{1,2})?(?![\d,])');

  /// The Latin pass and Tesseract read the Thai month "ธ.ค." as "5.A.",
  /// "S.A." or "5.a." (and glue it to the day: "115.a.2569" is
  /// "11 ธ.ค. 2569"). Only a day, that token and a year in a row is
  /// repaired, so other text is left alone.
  static String repairGarbledMonth(String line) => line.replaceAllMapped(
        RegExp(r'(?<![\dA-Za-z])(\d{1,2})\s*[5Ss]\s*\.\s*[Aa]\s*\.?\s*'
            r'(?=(?:25\d{2}|\d{2})(?![\d]))'),
        (m) => '${m[1]} ธ.ค. ',
      );

  static String _normalizeDigits(String text) {
    const thaiDigits = '๐๑๒๓๔๕๖๗๘๙';
    return text
        .replaceAllMapped(RegExp('[๐-๙０-９]'), (match) {
          final digit = match.group(0)!;
          final thai = thaiDigits.indexOf(digit);
          return '${thai >= 0 ? thai : digit.codeUnitAt(0) - 0xFF10}';
        })
        // Tesseract often returns "ำ" as nikhahit + sara aa.
        .replaceAll('ํา', 'ำ')
        .replaceAll('ํ า', 'ำ')
        .replaceAll('：', ':')
        .replaceAll('／', '/')
        .replaceAll('．', '.')
        .replaceAll(RegExp(r'[‐‑‒–—−]'), '-')
        .replaceAllMapped(_clockWithLetterO, (m) {
          return m.group(0)!.replaceAll(RegExp('[Oo]'), '0');
        });
  }

  /// A clock such as "O1:30" where OCR read the digit 0 as the letter O. Needs
  /// a colon, at least one real digit and no letter next to it.
  static final _clockWithLetterO = RegExp(
      r'(?<![A-Za-z\d])(?=[0-2Oo]?[0-9Oo]:[0-5Oo][0-9Oo](?![A-Za-z\d]))(?=[^:]*\d|[^:]*:[^:]*\d)[0-2Oo]?[0-9Oo]:[0-5Oo][0-9Oo]');

  static double? _findAmount(List<String> lines) {
    var bestScore = -1;
    double? bestAmount;

    for (var index = 0; index < lines.length; index++) {
      final line = lines[index];
      final hasCue = _amountCue.hasMatch(line);
      if (_isNonAmountLine(line)) continue;

      final candidates = _amountPattern
          .allMatches(line)
          .map((match) => (value: match.group(0)!, context: line))
          .toList();
      if (candidates.isEmpty &&
          hasCue &&
          index + 1 < lines.length &&
          !_isNonAmountLine(lines[index + 1])) {
        candidates.addAll(
          _amountPattern.allMatches(lines[index + 1]).map((match) => (
                value: match.group(0)!,
                context: '${lines[index]} ${lines[index + 1]}',
              )),
        );
      }

      for (final candidate in candidates) {
        final value = double.tryParse(candidate.value.replaceAll(',', ''));
        if (value == null || value <= 0 || value > 1000000000) continue;

        final hasDecimals = candidate.value.contains('.');
        final isGrouped = candidate.value.contains(',');
        final hasBahtCurrency = _bahtCurrencyCue.hasMatch(candidate.context);
        if (!hasCue && !hasDecimals && !isGrouped && !hasBahtCurrency) {
          continue;
        }

        final score = (hasBahtCurrency ? 20 : 0) +
            (_paidAmountCue.hasMatch(candidate.context) ? 40 : 0) +
            (hasCue ? 10 : 0) +
            (hasDecimals ? 4 : 0) +
            (isGrouped ? 2 : 0);
        if (score > bestScore) {
          bestScore = score;
          bestAmount = value;
        }
      }
    }

    return bestAmount;
  }

  static bool _isNonAmountLine(String line) =>
      _datePattern.hasMatch(line) ||
      _textDatePattern.hasMatch(line) ||
      _monthFirstDatePattern.hasMatch(line) ||
      _yearFirstNamedDatePattern.hasMatch(line) ||
      _splitDateHead.hasMatch(line) ||
      _timePattern.hasMatch(line) ||
      _clockCue.matchAsPrefix(line) != null ||
      _transactionClockCue.matchAsPrefix(line) != null ||
      _clockIn(line) != null ||
      _nonAmountCue.hasMatch(line) ||
      _transactionNumberCue.hasMatch(line);

  static List<String> _joinSplitDateLines(List<String> lines) {
    final joined = <String>[];
    for (var index = 0; index < lines.length; index++) {
      final line = lines[index];
      if (index + 1 < lines.length &&
          _splitDateHead.hasMatch(line) &&
          _datesInLine(line).isEmpty) {
        final continuation = lines[index + 1];
        final year = _splitDateYear.firstMatch(continuation);
        if (year != null) {
          final trailing = continuation.substring(year.end).trim();
          if (trailing.isEmpty ||
              _clockIn(trailing) != null ||
              _clockCue.matchAsPrefix(trailing) != null) {
            final combined = '$line $continuation';
            if (_datesInLine(combined).isNotEmpty) {
              joined.add(combined);
              index++;
              continue;
            }
          }
        }
      }
      joined.add(line);
    }
    return joined;
  }

  static ({DateTime date, bool hasTime, int confidence})? _findTimestamp(
    List<String> lines,
  ) {
    final datesByLine = lines.map(_datesInLine).toList();
    final fieldsByLine =
        lines.map((line) => _dateFieldCue.allMatches(line).toList()).toList();
    DateTime? bestDate;
    Duration? bestClock;
    var bestScore = -1;
    final possibleDates = <DateTime>{};

    for (var index = 0; index < lines.length; index++) {
      final line = lines[index];
      final dates = datesByLine[index];
      final fields = fieldsByLine[index];
      for (var position = 0; position < dates.length; position++) {
        final match = dates[position];
        final field =
            fields.where((field) => field.end <= match.start).lastOrNull;
        // A field label can be on the preceding line, above its value.
        final previousField = index > 0 && datesByLine[index - 1].isEmpty
            ? fieldsByLine[index - 1].lastOrNull
            : null;
        final inheritedLabel = previousField != null &&
                lines[index - 1]
                    .substring(previousField.end)
                    .replaceFirst(_titleSeparators, '')
                    .isEmpty
            ? previousField.group(0)
            : null;
        final label = field?.group(0) ?? inheritedLabel;
        if (label != null && _ignoredTimestampCue.hasMatch(label)) continue;
        possibleDates.add(match.date);

        final nextField =
            fields.where((field) => field.start >= match.end).firstOrNull;
        var end = nextField?.start ?? line.length;
        if (position + 1 < dates.length && dates[position + 1].start < end) {
          end = dates[position + 1].start;
        }
        var clock = _clockIn(line.substring(match.end, end));
        if (clock == null && position == 0) {
          clock = _clockIn(line.substring(field?.end ?? 0, match.start));
        }
        if (clock == null && end == line.length) {
          clock = _clockOnFollowingLines(
            lines,
            index,
            hasClockLabel: _clockCue.hasMatch(line.substring(match.end, end)),
          );
        }
        if (clock == null && position == 0 && index > 0) {
          final previousLine = lines[index - 1];
          final previousClockIsSeparate = _clockCue.hasMatch(previousLine) &&
              !_dateFieldCue.hasMatch(previousLine) &&
              (index < 2 || !_ignoredTimestampCue.hasMatch(lines[index - 2]));
          if (previousClockIsSeparate) clock = _clockIn(previousLine);
        }

        final priority = label == null
            ? 0
            : _transactionDateCue.hasMatch(label)
                ? 2
                : 1;
        final score = priority * 2 + (clock == null ? 0 : 1);
        if (score > bestScore) {
          bestScore = score;
          bestDate = match.date;
          bestClock = clock;
        }
      }
    }
    if (bestDate == null) return null;

    // A separately printed transaction time is safe to use when there is
    // just one date, or the chosen date is explicitly a transaction date.
    if (bestClock == null && (possibleDates.length == 1 || bestScore >= 4)) {
      bestClock = _separateTransactionClock(lines);
    }
    if (bestClock == null) {
      return (date: bestDate, hasTime: false, confidence: bestScore);
    }
    return (
      date: DateTime(
        bestDate.year,
        bestDate.month,
        bestDate.day,
        bestClock.inHours,
        bestClock.inMinutes % 60,
        bestClock.inSeconds % 60,
      ),
      hasTime: true,
      confidence: bestScore | 1,
    );
  }

  static final _clockPadding = RegExp(
    r'^[\s,;@|()‐‑‒–—−-]*(?:T|at|เมื่อ)?[\s,;@|()‐‑‒–—−-]*$',
    caseSensitive: false,
  );
  static final _clockSuffix =
      RegExp('^\\s*$_clockPeriod', caseSensitive: false);

  static Duration? _clockIn(String text, {bool hasClockLabel = false}) {
    for (final pattern in [_timePattern, _dottedTimePattern]) {
      for (final match in pattern.allMatches(text)) {
        final prefix = text.substring(0, match.start);
        final inlineLabel =
            _clockCue.hasMatch(prefix) && !_referenceDigit.hasMatch(prefix);
        if (!_clockPadding.hasMatch(prefix) && !inlineLabel) {
          continue;
        }
        final qualifier = match.group(4)?.toLowerCase();
        if (pattern == _dottedTimePattern &&
            !hasClockLabel &&
            !inlineLabel &&
            qualifier == null) {
          continue;
        }
        var hour = int.parse(match.group(1)!);
        final minute = int.parse(match.group(2)!);
        final second = int.tryParse(match.group(3) ?? '') ?? 0;
        if (minute > 59 || second > 59) continue;
        if (qualifier?.startsWith('a') == true ||
            qualifier?.startsWith('p') == true) {
          if (hour < 1 || hour > 12) continue;
          hour = hour % 12 + (qualifier!.startsWith('p') ? 12 : 0);
        }
        if (hour > 23) continue;
        return Duration(hours: hour, minutes: minute, seconds: second);
      }
    }
    return null;
  }

  static Duration? _clockOnFollowingLines(
    List<String> lines,
    int index, {
    bool hasClockLabel = false,
  }) {
    for (var next = index + 1;
        next < lines.length && next <= index + 2;
        next++) {
      final line = lines[next];
      if (_dateFieldCue.hasMatch(line) ||
          (!hasClockLabel && _datesInLine(line).isNotEmpty)) {
        break;
      }
      final time = _clockIn(line, hasClockLabel: hasClockLabel);
      if (time != null) return time;
      if (!_clockCue.hasMatch(line) || _referenceDigit.hasMatch(line)) break;
      hasClockLabel = true;
    }
    return null;
  }

  static Duration? _separateTransactionClock(List<String> lines) {
    final clocks = <Duration>{};
    for (var index = 0; index < lines.length; index++) {
      final line = lines[index];
      final label = _transactionClockCue.firstMatch(line);
      if (label == null || _ignoredTimestampCue.hasMatch(line)) continue;
      final value =
          line.substring(label.end).replaceFirst(_titleSeparators, '');
      final time = _clockIn(value, hasClockLabel: true) ??
          (value.isEmpty
              ? _clockOnFollowingLines(lines, index, hasClockLabel: true)
              : null);
      if (time != null) clocks.add(time);
    }
    return clocks.length == 1 ? clocks.single : null;
  }

  static String _monthPattern(String month) {
    if (month.codeUnitAt(0) < 0x0E00) return '${RegExp.escape(month)}\\.?';
    final characters = month.split('').map(RegExp.escape);
    return month.length <= 3
        ? '${characters.take(month.length - 1).join(r'\s*')}\\s*\\.?\\s*${characters.last}\\.?'
        : characters.join(r'\s*');
  }

  static List<({DateTime date, int start, int end})> _datesInLine(String line) {
    final dates = <({DateTime date, int start, int end})>[];
    void add(DateTime? date, RegExpMatch match) {
      if (date == null) return;
      dates.add((date: date, start: match.start, end: match.end));
    }

    for (final match in _datePattern.allMatches(line)) {
      final first = int.parse(match.group(1)!);
      final second = int.parse(match.group(3)!);
      final third = int.parse(match.group(5)!);
      final isYearFirst = match.group(1)!.length == 4;
      final year = isYearFirst ? first : third;
      final era = match.group(4);
      final dayFirst = isYearFirst ||
          _isBuddhistYear(year, era) ||
          first > 12 ||
          second <= 12;
      if (match.group(2) == '.' &&
          match.group(5)!.length == 2 &&
          (_clockSuffix.hasMatch(line.substring(match.end)) ||
              _clockCue.hasMatch(line.substring(0, match.start)))) {
        continue;
      }
      add(
        _makeDate(
          day: isYearFirst ? third : (dayFirst ? first : second),
          month: dayFirst ? second : first,
          year: year,
          era: era,
        ),
        match,
      );
    }

    for (final match in _textDatePattern.allMatches(line)) {
      final month = _monthFromToken(match.group(2)!);
      if (month == null) continue;
      add(
        _makeDate(
          day: int.parse(match.group(1)!),
          month: month,
          year: int.parse(match.group(4)!),
          era: match.group(3),
        ),
        match,
      );
    }

    // Tesseract often garbles a Thai month abbreviation ("ค.ุย." for ก.ย.).
    // Resolve it only when the plain patterns found nothing at that place.
    for (final match in _fuzzyThaiDate.allMatches(line)) {
      final overlapping =
          dates.where((d) => d.start < match.end && match.start < d.end);
      // A plain date that starts at or before this one stays. One that starts
      // inside it is a tail of the same text ("19 ต๓ต.ค. 69" also reads as
      // "3 ต.ค. 69") and is replaced by the full date.
      if (overlapping.any((d) => d.start <= match.start)) continue;
      final month = _fuzzyThaiMonth(match.group(2)!);
      if (month == null) continue;
      dates.removeWhere((d) => d.start < match.end && match.start < d.end);
      final day = int.parse(match.group(1)!);
      final year = int.parse(match.group(3)!);
      add(_makeDate(day: day, month: month, year: year), match);
    }

    for (final match in _monthFirstDatePattern.allMatches(line)) {
      final month = _monthFromToken(match.group(1)!);
      if (month == null) continue;
      add(
        _makeDate(
          day: int.parse(match.group(2)!),
          month: month,
          year: int.parse(match.group(4)!),
          era: match.group(3),
        ),
        match,
      );
    }
    for (final match in _yearFirstNamedDatePattern.allMatches(line)) {
      final month = _monthFromToken(match.group(2)!);
      if (month == null) continue;
      add(
        _makeDate(
          day: int.parse(match.group(3)!),
          month: month,
          year: int.parse(match.group(1)!),
        ),
        match,
      );
    }
    dates.sort((a, b) {
      final startOrder = a.start.compareTo(b.start);
      return startOrder == 0 ? b.end.compareTo(a.end) : startOrder;
    });
    // Competing date styles can match overlapping parts of one timestamp.
    // Keep the earlier complete match so a second value cannot split it.
    final distinctDates = <({DateTime date, int start, int end})>[];
    for (final candidate in dates) {
      if (distinctDates.isEmpty || candidate.start >= distinctDates.last.end) {
        distinctDates.add(candidate);
      }
    }
    return distinctDates;
  }

  // "29 พ.ย. 69", "29 พ.ย. 2569": the year is 4 digits (Buddhist) or 2 digits.
  static final _fuzzyThaiDate = RegExp(
      r'(?<![A-Za-z\d])(\d{1,2})\s+(?=\S*[^\d\s.])(\S{2,7}?)\s+(25\d{2}|[67]\d)(?!\d)');

  /// Thai letters of the abbreviation's first and second consonant, by month.
  static const _monthConsonants = <(String, String, int)>[
    ('ม', 'ค', 1), ('ก', 'พ', 2), ('ม', 'ค', 3), ('ม', 'ย', 4),
    ('พ', 'ค', 5), ('ม', 'ย', 6), ('ก', 'ค', 7), ('ส', 'ค', 8),
    ('ก', 'ย', 9), ('ต', 'ค', 10), ('พ', 'ย', 11), ('ธ', 'ค', 12), //
  ];

  /// What each character the OCR returned for the FIRST consonant may really
  /// be. Learned from Tesseract's output on real Thai app slips (for example
  /// N, n and A stand for ก; a for ส; G and C for ต). O and 0 are ambiguous
  /// and leave several candidates.
  static const _firstReads = <String, Set<String>>{
    'ก': {'ก'}, 'N': {'ก'}, 'n': {'ก'}, 'A': {'ก'}, 'ค': {'ก'},
    // Lower-case a is read for both ส and ต in practice, so it stays ambiguous.
    'ส': {'ส'}, 'a': {'ส', 'ต'},
    'ต': {'ต'}, 'G': {'ต'}, 'C': {'ต'}, '3': {'ต'}, '๓': {'ต'},
    'พ': {'พ'}, 'W': {'พ'}, 'w': {'พ'},
    'ธ': {'ธ'}, 'ม': {'ม'},
    'O': {'ม', 'ต'}, '0': {'ม', 'ต', 'ส'}, //
  };

  /// The same for the LAST consonant (ค or ย).
  static const _secondReads = <String, Set<String>>{
    'ค': {'ค'}, 'A': {'ค'}, 'a': {'ค'}, 'L': {'ค'}, 'l': {'ค'},
    'ย': {'ย'}, 'Y': {'ย'}, 'y': {'ย'}, 'W': {'ย'}, 'w': {'ย'},
    'J': {'ย'}, 'j': {'ย'}, 'g': {'ย'}, 'N': {'ย'}, '8': {'ย'},
    'พ': {'พ'}, //
  };

  /// Month from a mangled abbreviation, or null when more than one month is
  /// possible (nothing is guessed).
  static int? _fuzzyThaiMonth(String raw) {
    final hasI = raw.contains('ี'); // มี.ค.
    final hasIh = raw.contains('ิ'); // มิ.ย.
    final hasE = raw.contains('เ'); // เม.ย.
    final letters = raw.replaceAll(RegExp(r'[ัิ-ฺเ็-๎ุู.\s]'), '');
    if (letters.length < 2 || letters.length > 4) return null;
    final first = _firstReads[letters[0]];
    final second = _secondReads[letters[letters.length - 1]];
    if (first == null || second == null) return null;
    final months = <int>{
      for (final (f, s, m) in _monthConsonants)
        if (first.contains(f) && second.contains(s)) m,
    };
    // Same consonants, different months: the vowel mark decides.
    if (months.containsAll({1, 3}) && months.difference({1, 3}).isEmpty) {
      return hasI ? 3 : (hasIh || hasE ? null : 1);
    }
    if (months.containsAll({4, 6}) && months.difference({4, 6}).isEmpty) {
      return hasIh ? 6 : (hasE ? 4 : null);
    }
    return months.length == 1 ? months.single : null;
  }

  static int? _monthFromToken(String token) =>
      _monthNumbers[token.toLowerCase().replaceAll(RegExp(r'[.\s]'), '')];

  static bool _isBuddhistYear(int year, String? era) {
    if (era != null) {
      return era.startsWith('พ') || era.toLowerCase().startsWith('b');
    }
    return year >= 2400 || (year >= 50 && year < 100);
  }

  static DateTime? _makeDate({
    required int day,
    required int month,
    required int year,
    String? era,
  }) {
    final buddhistEra = _isBuddhistYear(year, era);
    if (year < 100) {
      year += buddhistEra ? 2500 - 543 : 2000;
    } else if (buddhistEra) {
      year -= 543;
    }

    if (year < 1900 || year > 2199 || month < 1 || month > 12 || day < 1) {
      return null;
    }
    final date = DateTime(year, month, day);
    return date.year == year && date.month == month && date.day == day
        ? date
        : null;
  }

  static ({String value, int confidence})? _findTransactionNumber(
    List<String> lines,
  ) {
    final normalized = lines.map(_normalizeReferenceLine).toList();
    ({String value, int confidence})? best;
    for (var index = 0; index < normalized.length; index++) {
      var text = normalized[index];
      final firstLineLength = text.length;
      for (var lastLine = index;
          lastLine < normalized.length && lastLine <= index + 2;
          lastLine++) {
        final lastLineStart = lastLine == index ? 0 : text.length + 1;
        if (lastLine != index) text = '$text ${normalized[lastLine]}';
        for (final label in _transactionNumberCue.allMatches(text)) {
          // Combine lines only when the label itself crosses their boundaries.
          if (lastLine != index &&
              (label.start >= firstLineLength || label.end <= lastLineStart)) {
            continue;
          }
          final isSpecific = _specificReferenceCue.matchAsPrefix(
                text,
                label.start,
              ) !=
              null;
          final isExplicit = _explicitReferenceCue.hasMatch(label.group(0)!);
          final value = text
              .substring(label.end)
              .replaceFirst(_referencePrefix, '')
              .trim();
          if (_numberedReference.hasMatch(value) ||
              _isReferenceQualifier(text, label.start)) {
            continue;
          }
          final reference = _referenceAfterLabel(
            normalized,
            lastLine,
            value,
            allowTruncated: isExplicit,
          );
          if (reference == null) continue;
          // A wallet receipt can print both the internal transaction number
          // and a separate reference number. Use the reference in that case.
          final confidence = isExplicit && isSpecific
              ? 5
              : isExplicit
                  ? 4
                  : isSpecific
                      ? 3
                      : 2;
          if (best == null || confidence > best.confidence) {
            best = (value: reference, confidence: confidence);
          }
        }
      }
    }
    return best;
  }

  static bool _isReferenceQualifier(String text, int labelStart) {
    final preceding =
        text.substring(0, labelStart).split(_referenceValueSuffix).last.trim();
    if (_nonTransactionIdCue.hasMatch(preceding)) return true;
    // A date or time already printed before the reference is its own field,
    // even when OCR did not retain any separator between the two labels.
    return _referenceNeighborCue.hasMatch(preceding) &&
        _datesInLine(preceding).isEmpty &&
        _clockIn(preceding) == null;
  }

  static String _normalizeReferenceLine(String text) {
    final ascii = String.fromCharCodes(
      text.runes.map(
          (char) => char >= 0xFF01 && char <= 0xFF5E ? char - 0xFEE0 : char),
    );
    return ascii
        .replaceAll(RegExp(r'[‐‑‒–—−]'), '-')
        .replaceAll(_referenceSpacing, ' ')
        .trim();
  }

  static String? _referenceAfterLabel(
    List<String> lines,
    int labelLine,
    String inline, {
    required bool allowTruncated,
  }) {
    final valueLine = inline.isEmpty ? labelLine + 1 : labelLine;
    if (valueLine >= lines.length) return null;
    var value = (inline.isEmpty ? lines[valueLine] : inline)
        .replaceFirst(_referenceValuePrefix, '');
    final truncated = _truncatedReference.firstMatch(value);
    if (truncated != null) {
      if (!allowTruncated) return null;
      value = value.substring(0, truncated.start);
    }
    var fragment = _referenceFragment(
      value,
      standalone: inline.isEmpty,
    );
    // A K PLUS code on its own line is unmistakable even when the icons or
    // QR art beside it were read as stray symbols.
    if ((fragment == null || _validReference(fragment) == null) &&
        labelLine + 1 < lines.length) {
      final below =
          lines[labelLine + 1].replaceFirst(_referenceValuePrefix, '');
      final code = _kPlusReference.firstMatch(below)?.group(1);
      if (code != null) return repairBankCode(code);
    }
    if (fragment == null) return null;

    final reference = _validReference(fragment);
    if (truncated != null) return reference == null ? null : '$reference…';
    if (valueLine + 1 >= lines.length) return reference;
    final continuation = _referenceFragment(
      lines[valueLine + 1],
      standalone: true,
    );
    if (continuation == null) return reference;
    final hasSplitSeparator =
        _referenceSeparator.hasMatch(fragment[fragment.length - 1]) ||
            _referenceSeparator.hasMatch(continuation[0]);
    final isLongNumericCode = _onlyReferenceDigits.hasMatch(fragment) &&
        _onlyReferenceDigits.hasMatch(continuation) &&
        fragment.length + continuation.length >= 16;
    final likelyCodeFragment = fragment.length < 16 &&
        continuation.length >= 4 &&
        !_commonAccountOrTaxLength.hasMatch(continuation) &&
        (reference == null ||
            _referenceSeparator.hasMatch(fragment) ||
            _referenceLetters.hasMatch(continuation) ||
            isLongNumericCode);
    if (hasSplitSeparator || likelyCodeFragment) {
      return _validReference('$fragment$continuation') ?? reference;
    }
    return reference;
  }

  static String? _referenceFragment(
    String value, {
    required bool standalone,
  }) {
    final nextLabel = _transactionNumberCue.firstMatch(value);
    if (_referenceNeighborCue.hasMatch(value) ||
        nextLabel?.start == 0 ||
        (_textDatePattern.matchAsPrefix(value) != null ||
                _monthFirstDatePattern.matchAsPrefix(value) != null ||
                _yearFirstNamedDatePattern.matchAsPrefix(value) != null) &&
            _datesInLine(value).isNotEmpty) {
      return null;
    }
    final punctuation = _referenceValueSuffix.firstMatch(value);
    var end = value.length;
    if (nextLabel != null) end = nextLabel.start;
    if (punctuation != null && punctuation.start < end) end = punctuation.start;
    if (standalone &&
        (nextLabel != null ||
            (punctuation != null &&
                value.substring(punctuation.end).trim().isNotEmpty))) {
      return null;
    }
    final tokens = value.substring(0, end).trim().split(' ');
    final compact = StringBuffer();
    for (var index = 0; index < tokens.length; index++) {
      final token = tokens[index];
      final isCode = _referenceToken.hasMatch(token) &&
          !_referenceNeighborCue.hasMatch(token) &&
          (_referenceDigit.hasMatch(token) ||
              _referenceSeparator.hasMatch(token) ||
              (token.length == 1 && token == token.toUpperCase()) ||
              (token.length <= 6 &&
                  index + 1 < tokens.length &&
                  (_referenceDigit.hasMatch(tokens[index + 1]) ||
                      _referenceSeparator.hasMatch(tokens[index + 1]))));
      if (!isCode) {
        if (standalone ||
            _datePattern.hasMatch(token) ||
            token.startsWith('.')) {
          return null;
        }
        break;
      }
      compact.write(token);
    }

    final fragment = compact.toString();
    if (fragment.isEmpty ||
        _datePattern.firstMatch(fragment)?.group(0) == fragment ||
        _accountOrTaxNumber.hasMatch(fragment) ||
        (fragment.toLowerCase().contains('xx') &&
            _maskedAccountNumber.hasMatch(fragment))) {
      return null;
    }
    return fragment;
  }

  /// Either 12 digits + 3 letters + 5 digits (transfers) or 18 digits
  /// (top-ups and bill payments). OCR may read 0 as O, so O is allowed in the
  /// digit groups and repaired afterwards. Found anywhere on the line because
  /// stray icons or QR art often sit before it.
  static final _kPlusReference = RegExp(
      r'(?<![A-Za-z0-9])([0-9Oo]{12}[A-Za-z]{3}[0-9Oo]{5}|\d{18})(?![A-Za-z0-9])');

  /// K PLUS codes are 12 digits, 3 letters and 5 digits. OCR often reads the
  /// digit 0 as the letter O inside the digit groups; fix only that, and only
  /// when the code has exactly this shape.
  static String repairBankCode(String code) {
    final m =
        RegExp(r'^([0-9Oo]{12})([A-Za-z]{3})([0-9Oo]{5})$').firstMatch(code);
    if (m == null) return code;
    String digits(String s) => s.replaceAll(RegExp('[Oo]'), '0');
    return '${digits(m.group(1)!)}${m.group(2)!.toUpperCase()}${digits(m.group(3)!)}';
  }

  // 12 digits (0, 2-digit year, day of year, HHMMSS), 3 letters, 5 digits; or
  // 18 digits. Characters OCR confuses with digits / letters are accepted here
  // and corrected by [_bankCodeFrom].
  static final _bankCodeCandidate = RegExp(
      r'(?<![A-Za-z0-9])([0-9Oo]{12})([A-Za-z0-9]{3})([0-9Oo]{5})(?![A-Za-z0-9])|'
      r'(?<![A-Za-z0-9])([0-9Oo]{18})(?![A-Za-z0-9])');

  /// Reads the code out of several OCR passes over the same crop. Spaces are
  /// ignored (the code is often split), every start position is tried, and the
  /// candidate seen in most passes wins, so one misread pass cannot decide.
  static SlipOcrResult? fromCodePasses(List<String> texts) {
    final votes = <String, int>{};
    for (final text in texts) {
      final flat = _normalizeDigits(text).replaceAll(RegExp(r'\s+'), '');
      final seen = <String>{};
      for (var i = 0; i + 18 <= flat.length; i++) {
        final m = _bankCodeAt.matchAsPrefix(flat, i);
        if (m == null) continue;
        final code = _bankCodeFrom(m);
        if (code != null) seen.add(code);
      }
      for (final code in seen) {
        votes[code] = (votes[code] ?? 0) + 1;
      }
    }
    if (votes.isEmpty) return null;
    final best = votes.entries.reduce((a, b) => b.value > a.value ? b : a);
    // Two passes agreeing outrank the general reading; a lone pass only ties.
    return SlipOcrResult(
        transactionNumber: best.key,
        referenceConfidence: best.value >= 2 ? 6 : 5);
  }

  static final _bankCodeAt =
      RegExp(r'([0-9Oo]{12})([A-Za-z0-9]{3})([0-9Oo]{5})|([0-9Oo]{18})');

  static String? _findBankCode(List<String> lines) {
    for (final line in lines) {
      for (final m in _bankCodeCandidate.allMatches(line)) {
        final code = _bankCodeFrom(m);
        if (code != null) return code;
      }
    }
    return null;
  }

  static String? _bankCodeFrom(Match m) {
    String digits(String s) => s.replaceAll(RegExp('[Oo]'), '0');
    final head = digits(m.group(1) ?? m.group(4)!.substring(0, 12));
    if (!_plausibleBankStamp(head)) return null;
    if (m.group(4) != null) return digits(m.group(4)!);
    // Letters: A-D, then T/P/Q/O, then F/M/R/P. Fix the look-alikes OCR
    // swaps in (8 for B, I or l for T, 0 for O) and nothing else.
    const first = {'8': 'B', '4': 'A'};
    const second = {'I': 'T', 'l': 'T', '1': 'T', '0': 'O'};
    final g = m.group(2)!;
    final a = first[g[0]] ?? g[0].toUpperCase();
    final b = second[g[1]] ?? g[1].toUpperCase();
    final c = g[2].toUpperCase();
    if (!'ABCD'.contains(a) || !'TPQO'.contains(b) || !'FMRP'.contains(c)) {
      return null;
    }
    return '$head$a$b$c${digits(m.group(3)!)}';
  }

  static bool _plausibleBankStamp(String head) {
    if (head.length != 12 || head[0] != '0') return false;
    final year = int.parse(head.substring(1, 3));
    final day = int.parse(head.substring(3, 6));
    final hour = int.parse(head.substring(6, 8));
    final minute = int.parse(head.substring(8, 10));
    final second = int.parse(head.substring(10, 12));
    return year >= 15 &&
        year <= 45 &&
        day >= 1 &&
        day <= 366 &&
        hour < 24 &&
        minute < 60 &&
        second < 60;
  }

  static String? _validReference(String value) =>
      _transactionNumberValue.hasMatch(value) && _referenceDigit.hasMatch(value)
          ? value
          : null;

  static String? _findUnlabeledReference(List<String> lines) {
    // Latin OCR can omit Thai labels. Only use a long standalone code if the
    // slip also contains an amount, a date, and a transfer or bank cue.
    final candidates = <String>{};
    for (var index = 0; index < lines.length; index++) {
      if (index > 0 && _nonTransactionIdCue.hasMatch(lines[index - 1])) {
        continue;
      }
      final line = _normalizeReferenceLine(lines[index]);
      final fragment = _referenceFragment(line, standalone: true);
      if (fragment != null &&
          _longUnlabeledReference.hasMatch(fragment) &&
          _validReference(fragment) != null) {
        candidates.add(fragment);
      }
    }
    return candidates.length == 1 ? candidates.single : null;
  }
}
