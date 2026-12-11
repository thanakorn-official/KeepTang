import 'dart:io';

import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/services/app_check_service.dart';

void main() {
  test('release builds prove themselves with Play Integrity', () {
    expect(AppCheckService.providerFor(release: true),
        isA<AndroidPlayIntegrityProvider>());
  });

  test('debug builds use the debug provider, with no token in the code', () {
    final provider = AppCheckService.providerFor(release: false);
    expect(provider, isA<AndroidDebugProvider>());
    expect((provider as AndroidDebugProvider).debugToken, isNull);
  });

  test('no debug token is written anywhere in lib/', () {
    final uuid = RegExp(
        r'[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
        caseSensitive: false);
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final text = f.readAsStringSync();
      expect(text.contains('debugToken:'), isFalse, reason: f.path);
      expect(uuid.hasMatch(text), isFalse, reason: f.path);
    }
  });

  test('main starts App Check after Firebase and before the app runs', () {
    final main = File('lib/main.dart').readAsStringSync();
    final init = main.indexOf('Firebase.initializeApp(');
    final check = main.indexOf('AppCheckService.start()');
    final run = main.indexOf('runApp(');
    expect(init, greaterThan(0));
    expect(check, greaterThan(init));
    expect(run, greaterThan(check));
  });

  test('if App Check cannot start, the app still starts', () async {
    // Here Firebase is not set up at all, so activate fails: start() must
    // swallow it.
    await AppCheckService.start(release: true);
  });
}
