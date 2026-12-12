import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Until v1.5.8 every release was signed with the Android debug key, whose
/// password everybody knows. The release workflow now refuses to publish an
/// APK that is not signed with the KeepTang release key (KT-011).
void main() {
  final workflow = File('.github/workflows/release.yml').readAsStringSync();
  const releaseKey =
      '6b5edfd5968f8f29f9a838fcf250e04b8aa399c80da914fffc423b633e5f312c';
  const debugKey =
      '7ec22b620d767c057da6ca505831fdc82d99bdeb209eabcf02f89e24ea39c884';

  test('the release workflow checks the APK certificate', () {
    expect(workflow, contains('apksigner'));
    expect(workflow, contains('EXPECTED_CERT_SHA256: $releaseKey'));
    expect(workflow, contains('exit 1'));
  });

  test('the check runs before anything is published', () {
    final check = workflow.indexOf('Check the APK is signed');
    final publish = workflow.indexOf('softprops/action-gh-release');
    expect(check, greaterThan(0));
    expect(publish, greaterThan(check));
  });

  test('the expected key is not the old debug key', () {
    expect(workflow.toLowerCase(), isNot(contains(debugKey)));
  });

  test('no keystore or signing secret is in the repository', () {
    final tracked = Process.runSync('git', ['ls-files']).stdout as String;
    for (final name in tracked.split('\n')) {
      expect(name, isNot(endsWith('.jks')), reason: name);
      expect(name, isNot(endsWith('.keystore')), reason: name);
      expect(name, isNot(endsWith('key.properties')), reason: name);
    }
  });
}
