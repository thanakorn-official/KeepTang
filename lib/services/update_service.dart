import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A version published on GitHub Releases by the release workflow.
class AppRelease {
  const AppRelease({
    required this.version,
    required this.notes,
    required this.apkUrl,
    required this.pageUrl,
    this.apkSize,
  });

  /// "1.5.3" (the tag without its "v").
  final String version;
  final String notes;
  final String apkUrl;
  final String pageUrl;
  final int? apkSize;
}

/// Finds a newer release on GitHub, downloads its APK and hands it to
/// Android's installer (which asks the user to confirm). Android only: the
/// releases carry an APK.
class UpdateService {
  UpdateService._();

  static const repo = 'thanakorn-official/KeepTang';
  static const _channel = MethodChannel('keeptang/update');
  static const _lastCheckKey = 'update_last_check';
  static const _skippedKey = 'update_skipped_version';

  /// This build's version, as the build tool stamped it.
  static String get currentVersion => appBuildName ?? '0.0.0';
  static String? get currentBuild => appBuildNumber;

  static bool get supported => !kIsWeb && Platform.isAndroid;

  /// Compares dotted versions: "1.10.0" is newer than "1.9.3". A leading
  /// "v" and anything after "+" or "-" are ignored.
  static int compare(String a, String b) {
    List<int> parts(String v) => v
        .trim()
        .replaceFirst(RegExp(r'^[vV]'), '')
        .split(RegExp(r'[+\-]'))
        .first
        .split('.')
        .map((p) => int.tryParse(p) ?? 0)
        .toList();
    final x = parts(a), y = parts(b);
    for (var i = 0; i < 3; i++) {
      final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
      if (d != 0) return d.sign;
    }
    return 0;
  }

  /// Reads one release from GitHub's API answer; null without an APK.
  @visibleForTesting
  static AppRelease? parseRelease(Map<String, dynamic> json) {
    final tag = '${json['tag_name'] ?? ''}'.trim();
    if (tag.isEmpty || json['draft'] == true || json['prerelease'] == true) {
      return null;
    }
    for (final asset in (json['assets'] as List? ?? const [])) {
      if (asset is! Map) continue;
      final name = '${asset['name'] ?? ''}'.toLowerCase();
      final url = '${asset['browser_download_url'] ?? ''}';
      if (!name.endsWith('.apk') || !url.startsWith('https://')) continue;
      return AppRelease(
        version: tag.replaceFirst(RegExp(r'^[vV]'), ''),
        notes: '${json['body'] ?? ''}'.trim(),
        apkUrl: url,
        pageUrl: '${json['html_url'] ?? ''}',
        apkSize: asset['size'] is int ? asset['size'] as int : null,
      );
    }
    return null;
  }

  /// The latest published release, or null when it cannot be read.
  static Future<AppRelease?> latest() async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.getUrl(
          Uri.parse('https://api.github.com/repos/$repo/releases/latest'));
      request.headers
        ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
        ..set(HttpHeaders.userAgentHeader, 'KeepTang-app');
      final response =
          await request.close().timeout(const Duration(seconds: 15));
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        return null;
      }
      final body = await response.transform(utf8.decoder).join();
      final json = jsonDecode(body);
      return json is Map<String, dynamic> ? parseRelease(json) : null;
    } finally {
      client.close(force: true);
    }
  }

  /// A release newer than this build, or null. With [quiet] (the automatic
  /// check at start), GitHub is asked at most every 12 hours and a version
  /// the user chose to skip is not offered again.
  static Future<AppRelease?> newer({bool quiet = false}) async {
    if (!supported) return null;
    final prefs = await SharedPreferences.getInstance();
    if (quiet) {
      final last = DateTime.tryParse(prefs.getString(_lastCheckKey) ?? '');
      if (last != null &&
          DateTime.now().difference(last) < const Duration(hours: 12)) {
        return null;
      }
    }
    final release = await latest();
    await prefs.setString(_lastCheckKey, DateTime.now().toIso8601String());
    if (release == null || compare(release.version, currentVersion) <= 0) {
      return null;
    }
    if (quiet && prefs.getString(_skippedKey) == release.version) return null;
    return release;
  }

  /// "Skip this version": the automatic check stays quiet about it.
  static Future<void> skip(String version) async =>
      (await SharedPreferences.getInstance()).setString(_skippedKey, version);

  /// Downloads the release's APK into the app's cache (reporting progress
  /// from 0 to 1, or null while the size is unknown) and opens Android's
  /// installer with it.
  static Future<void> downloadAndInstall(
    AppRelease release, {
    required void Function(double? progress) onProgress,
  }) async {
    final dir = Directory('${(await getTemporaryDirectory()).path}/updates');
    if (await dir.exists()) await dir.delete(recursive: true);
    await dir.create(recursive: true);
    final file = File('${dir.path}/KeepTang-${release.version}.apk');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(Uri.parse(release.apkUrl));
      request.headers.set(HttpHeaders.userAgentHeader, 'KeepTang-app');
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw HttpException('Download failed (${response.statusCode})');
      }
      final total = response.contentLength > 0
          ? response.contentLength
          : (release.apkSize ?? -1);
      final sink = file.openWrite();
      var received = 0;
      try {
        await for (final chunk in response) {
          sink.add(chunk);
          received += chunk.length;
          onProgress(total > 0 ? (received / total).clamp(0.0, 1.0) : null);
        }
      } finally {
        await sink.close();
      }
    } finally {
      client.close(force: true);
    }
    await _channel.invokeMethod<bool>('installApk', {'path': file.path});
  }
}
