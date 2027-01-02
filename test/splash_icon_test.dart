import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

/// Android 12+ crops the splash icon to a circle two thirds of the image
/// wide. The moai used to fill the whole image, so its edges were cut off.
/// Every visible pixel must sit inside that circle (art/icons.py in
/// the NOAH repository).
void main() {
  const res = 'android/app/src/main/res';

  for (final folder in ['drawable-mdpi', 'drawable-night-mdpi']) {
    testWidgets('$folder: the splash logo fits inside the visible circle',
        (tester) async {
      final pixels = await tester.runAsync(() async {
        final bytes =
            File('$res/$folder/android12splash.png').readAsBytesSync();
        final codec = await ui.instantiateImageCodec(bytes);
        final image = (await codec.getNextFrame()).image;
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        return (image.width, image.height, data!);
      });
      final (w, h, data) = pixels!;
      final radius = w / 3;
      var visible = 0;
      var outside = 0;
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          if (data.getUint8((y * w + x) * 4 + 3) <= 8) continue;
          visible++;
          final d = math.sqrt(
              math.pow(x + 0.5 - w / 2, 2) + math.pow(y + 0.5 - h / 2, 2));
          if (d > radius) outside++;
        }
      }
      expect(visible, greaterThan(0));
      expect(outside, 0);
    });
  }
}
