import 'package:flutter/foundation.dart';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'slip_ocr_parser.dart';
import 'slip_qr.dart';
import 'thai_slip_ocr.dart';

class SlipReadResult {
  const SlipReadResult(this.ocr, this.rawText, {this.qr});
  final SlipOcrResult ocr;

  /// The slip's verification QR code, when one was found and is valid.
  final SlipQr? qr;

  /// Raw OCR text (kept in memory only; never logged).
  final String rawText;
}

/// Image -> text -> [SlipOcrResult]. Shared by the dashboard and onboarding.
/// ML Kit and the Thai recognizer exist on Android/iOS only.
class SlipReaderService {
  SlipReaderService._();

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static Future<String> recognizeText(
      TextRecognizer recognizer, String imagePath) async {
    final recognized =
        await recognizer.processImage(InputImage.fromFilePath(imagePath));
    return recognized.text;
  }

  static Future<SlipOcrResult?> readThai(String imagePath) async {
    try {
      final readings = await ThaiSlipOcr.recognize(imagePath);
      if (readings == null || readings.isEmpty) return null;
      return readings.map(SlipOcrParser.parse).reduce(SlipOcrParser.merge);
    } catch (_) {
      return null;
    }
  }

  static Future<SlipOcrResult> enrichWithThai(
      SlipOcrResult latin, String imagePath) async {
    if (latin.title != null &&
        latin.referenceConfidence >= 4 &&
        !latin.hasTruncatedReference &&
        latin.amount != null &&
        latin.date != null &&
        latin.hasTime) {
      return latin;
    }
    final thai = await readThai(imagePath);
    return thai == null ? latin : SlipOcrParser.merge(thai, latin);
  }

  /// A K PLUS style code is printed over a textured background and is the
  /// field the general passes miss most (and misread most), so the lower part
  /// of the slip is read again with contrast stretching. Two passes that agree
  /// replace the general reading; a lone pass only fills a gap.
  static final _bankCodeShape = RegExp(r'^\d{12}[A-Z]{3}\d{5}$|^\d{18}$');
  static final _bankSlipCue = RegExp(r'ตรวจสอบส|เลขที่\s*รายการ');

  static Future<SlipOcrResult> withCodePass(
      SlipOcrResult result, String imagePath,
      {String readText = ''}) async {
    // The extra pass costs about as much as reading the whole slip, so only
    // slips that print a K PLUS style footer or label get it.
    final text = '${result.rawText ?? ''}\n$readText';
    final current = result.transactionNumber ?? '';
    if (!_bankSlipCue.hasMatch(text) && !_bankCodeShape.hasMatch(current)) {
      return result;
    }
    try {
      final texts = await ThaiSlipOcr.recognizeCode(imagePath);
      if (texts == null || texts.isEmpty) return result;
      final code = SlipOcrParser.fromCodePasses(texts);
      return code == null ? result : SlipOcrParser.merge(result, code);
    } catch (_) {
      return result;
    }
  }

  /// The slip verification QR code in the image, or null. Runs on the
  /// device (ML Kit); the image never leaves the phone.
  static Future<SlipQr?> readQr(String imagePath) async {
    if (!supported) return null;
    final scanner = BarcodeScanner(formats: [BarcodeFormat.qrCode]);
    try {
      final codes =
          await scanner.processImage(InputImage.fromFilePath(imagePath));
      return SlipQr.firstOf(codes.map((c) => c.rawValue));
    } catch (_) {
      return null;
    } finally {
      try {
        await scanner.close();
      } catch (_) {}
    }
  }

  /// Reads one image: text plus the slip's QR code. Returns null if OCR is
  /// unsupported or fails.
  static Future<SlipReadResult?> read(String imagePath) async {
    if (!supported) return null;
    final qr = await readQr(imagePath);
    final read = await _readText(imagePath);
    if (read == null || qr == null) return read;
    return SlipReadResult(qr.applyTo(read.ocr), read.rawText, qr: qr);
  }

  static Future<SlipReadResult?> _readText(String imagePath) async {
    final recognizer = TextRecognizer();
    try {
      final text = await recognizeText(recognizer, imagePath);
      final latin = SlipOcrParser.parse(text);
      // The Latin recognizer garbles Thai letters, so the Thai reader is the
      // primary source whenever it exists: both the parsed fields and the
      // raw text (names, banks) come from it. The Latin text only fills in
      // what the Thai pass missed.
      // A photo with (almost) no text is not a slip: skip the slow Thai pass.
      if (text.trim().length < 12) return SlipReadResult(latin, text);
      List<String>? thaiTexts;
      try {
        thaiTexts = await ThaiSlipOcr.recognize(imagePath);
      } catch (_) {}
      if (thaiTexts != null && thaiTexts.isNotEmpty) {
        final thai =
            thaiTexts.map(SlipOcrParser.parse).reduce(SlipOcrParser.merge);
        return SlipReadResult(
            await withCodePass(SlipOcrParser.merge(thai, latin), imagePath,
                readText: thaiTexts.join('\n')),
            thaiTexts.first);
      }
      final enriched = await enrichWithThai(latin, imagePath);
      return SlipReadResult(
          await withCodePass(enriched, imagePath, readText: text), text);
    } catch (_) {
      final thai = await readThai(imagePath);
      return thai == null ? null : SlipReadResult(thai, '');
    } finally {
      try {
        await recognizer.close();
      } catch (_) {}
    }
  }
}
