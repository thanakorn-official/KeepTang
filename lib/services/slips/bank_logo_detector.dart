import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

/// A grayscale picture, one byte per pixel.
class GrayImage {
  const GrayImage(this.width, this.height, this.pixels);
  final int width;
  final int height;
  final Uint8List pixels;
}

/// Finds a bank's logo in the header of a slip screenshot, to name the issuing
/// bank when OCR could not read its name.
///
/// This is template matching (normalised cross-correlation) against a few
/// small logo crops in `assets/bank_logos`, run on the top part of the slip
/// only. A logo that is not among the templates is simply not found: the
/// result is null, never a guess. It is a fallback; readable text wins.
class BankLogoDetector {
  BankLogoDetector._();

  /// Slips are scaled to this width, so the logo has about the same size on
  /// every phone.
  static const width = 240;

  /// How much of the slip, as a share of its width, counts as the header.
  static const headerShare = 0.30;

  /// Lowest correlation accepted as a match. Measured on the sample slips:
  /// no false match on other apps' slips at 0.70, but some Krungthai slips
  /// (different header artwork) fall below it and are left unnamed.
  static const threshold = 0.70;

  static const _assets = {
    'KBank': 'assets/bank_logos/kbank.png',
    'Krungthai': 'assets/bank_logos/krungthai.png',
    'TrueMoney': 'assets/bank_logos/truemoney.png',
  };

  static Map<String, GrayImage>? _templates;

  static Future<Map<String, GrayImage>> _loadTemplates() async {
    final cached = _templates;
    if (cached != null) return cached;
    final loaded = <String, GrayImage>{};
    for (final entry in _assets.entries) {
      final data = await rootBundle.load(entry.value);
      final gray = await _decode(data.buffer.asUint8List(), cropHeader: false);
      if (gray != null) loaded[entry.key] = gray;
    }
    return _templates = loaded;
  }

  /// The bank whose logo is in the slip image file's header, or null.
  static Future<String?> detect(Uint8List imageBytes) async {
    try {
      final templates = await _loadTemplates();
      if (templates.isEmpty) return null;
      final header = await _decode(imageBytes, cropHeader: true);
      if (header == null) return null;
      return await Isolate.run(() => match(header, templates));
    } catch (_) {
      return null;
    }
  }

  /// Decodes to grayscale at [width] pixels wide (templates keep their own
  /// size); with [cropHeader] only the top [headerShare] of the width.
  static Future<GrayImage?> _decode(Uint8List bytes,
      {required bool cropHeader}) async {
    final codec = await ui.instantiateImageCodec(bytes,
        targetWidth: cropHeader ? width : null);
    try {
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      final w = image.width;
      final h = cropHeader
          ? math.min(image.height, (w * headerShare).round())
          : image.height;
      image.dispose();
      if (data == null || w == 0 || h == 0) return null;
      final rgba = data.buffer.asUint8List();
      final gray = Uint8List(w * h);
      for (var i = 0; i < w * h; i++) {
        final o = i * 4;
        gray[i] =
            ((rgba[o] * 299 + rgba[o + 1] * 587 + rgba[o + 2] * 114) ~/ 1000);
      }
      return GrayImage(w, h, gray);
    } finally {
      codec.dispose();
    }
  }

  /// The best-matching template at or above [threshold], else null.
  static String? match(GrayImage header, Map<String, GrayImage> templates) {
    String? best;
    var bestScore = threshold;
    for (final entry in templates.entries) {
      final score = bestCorrelation(header, entry.value);
      if (score >= bestScore) {
        bestScore = score;
        best = entry.key;
      }
    }
    return best;
  }

  /// Highest normalised cross-correlation of [template] over [image]
  /// (-1..1; 1 = identical up to brightness and contrast).
  static double bestCorrelation(GrayImage image, GrayImage template) {
    final tw = template.width, th = template.height;
    final iw = image.width, ih = image.height;
    if (tw > iw || th > ih) return -1;
    final n = tw * th;
    var mean = 0.0;
    for (final p in template.pixels) {
      mean += p;
    }
    mean /= n;
    final t = Float64List(n);
    var tNorm = 0.0;
    for (var i = 0; i < n; i++) {
      t[i] = template.pixels[i] - mean;
      tNorm += t[i] * t[i];
    }
    tNorm = math.sqrt(tNorm);
    if (tNorm < 1e-6) return -1; // a flat template matches nothing

    final px = image.pixels;
    var best = -1.0;
    for (var y = 0; y + th <= ih; y++) {
      for (var x = 0; x + tw <= iw; x++) {
        var dot = 0.0, sum = 0.0, sumSq = 0.0;
        for (var j = 0; j < th; j++) {
          final row = (y + j) * iw + x;
          final trow = j * tw;
          for (var i = 0; i < tw; i++) {
            final v = px[row + i];
            dot += v * t[trow + i];
            sum += v;
            sumSq += v * v;
          }
        }
        final variance = sumSq - sum * sum / n;
        if (variance < 1e-6) continue;
        final score = dot / (math.sqrt(variance) * tNorm);
        if (score > best) best = score;
      }
    }
    return best;
  }
}
