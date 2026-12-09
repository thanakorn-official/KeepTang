import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/services/update_service.dart';

void main() {
  group('UpdateService.compare', () {
    test('orders by major, minor, then patch', () {
      expect(UpdateService.compare('1.5.1', '1.5.0'), 1);
      expect(UpdateService.compare('1.5.0', '1.5.1'), -1);
      expect(UpdateService.compare('1.10.0', '1.9.9'), 1);
      expect(UpdateService.compare('2.0.0', '1.99.99'), 1);
      expect(UpdateService.compare('1.5.0', '1.5.0'), 0);
    });

    test('ignores a leading v and build or pre-release parts', () {
      expect(UpdateService.compare('v1.5.2', '1.5.2'), 0);
      expect(UpdateService.compare('1.5.2+30', '1.5.2+9'), 0);
      expect(UpdateService.compare('V1.6.0', '1.5.9-beta'), 1);
    });

    test('treats missing parts as zero', () {
      expect(UpdateService.compare('1.5', '1.5.0'), 0);
      expect(UpdateService.compare('2', '1.9'), 1);
    });
  });

  group('UpdateService.parseRelease', () {
    Map<String, dynamic> release({
      String tag = 'v1.5.3',
      List<Map<String, dynamic>>? assets,
      bool draft = false,
      bool prerelease = false,
    }) =>
        {
          'tag_name': tag,
          'body': '- Faster slips\n- New about page',
          'html_url': 'https://github.com/o/r/releases/tag/$tag',
          'draft': draft,
          'prerelease': prerelease,
          'assets': assets ??
              [
                {
                  'name': 'KeepTang-v1.5.3.apk',
                  'browser_download_url':
                      'https://github.com/o/r/releases/download/v1.5.3/KeepTang-v1.5.3.apk',
                  'size': 1234,
                },
              ],
        };

    test('reads the version, the notes and the APK', () {
      final r = UpdateService.parseRelease(release())!;
      expect(r.version, '1.5.3');
      expect(r.notes, contains('Faster slips'));
      expect(r.apkUrl, endsWith('.apk'));
      expect(r.apkSize, 1234);
    });

    test('skips releases without an APK, drafts and pre-releases', () {
      expect(
          UpdateService.parseRelease(release(assets: [
            {
              'name': 'notes.txt',
              'browser_download_url': 'https://x/notes.txt',
            },
          ])),
          isNull);
      expect(UpdateService.parseRelease(release(draft: true)), isNull);
      expect(UpdateService.parseRelease(release(prerelease: true)), isNull);
      expect(UpdateService.parseRelease(release(tag: '')), isNull);
    });

    test('never follows a download link that is not https', () {
      expect(
          UpdateService.parseRelease(release(assets: [
            {'name': 'a.apk', 'browser_download_url': 'http://x/a.apk'},
          ])),
          isNull);
    });
  });
}
