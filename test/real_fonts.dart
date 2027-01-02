import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The app's own fonts, for tests that ask what fits where.
Future<void> loadFonts() async {
  final list =
      jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final f in list) {
    final loader = FontLoader(f['family'] as String);
    for (final a in f['fonts'] as List) {
      loader.addFont(rootBundle.load(a['asset'] as String));
    }
    await loader.load();
  }
}

/// A picture of the page as it stands, into the folder named by `LOOK`; does
/// nothing without one.
Future<void> picture(WidgetTester tester, String name) async {
  final out = Platform.environment['LOOK'];
  if (out == null) return;
  final box = tester.binding.renderViews.first;
  await tester.runAsync(() async {
    final layer = box.debugLayer! as OffsetLayer;
    final image = await layer
        .toImage(Offset.zero & (box.size * tester.view.devicePixelRatio));
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}
