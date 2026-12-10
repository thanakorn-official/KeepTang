import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Keeps the original slip image of a transaction on this device, so the
/// transaction can show its source slip later. The transaction stores only
/// the file name (`slipImage`); the file lives in the app's private storage
/// and is not synced to the cloud.
class SlipImageStore {
  SlipImageStore._();

  static final _random = Random.secure();

  static Future<Directory> _dir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}slips');
    await dir.create(recursive: true);
    return dir;
  }

  static String _newName(String extension) {
    final safe = extension.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    final id =
        '${DateTime.now().microsecondsSinceEpoch}_${_random.nextInt(1 << 30)}';
    return '$id.${safe.isEmpty ? 'jpg' : safe}';
  }

  /// Copies the image at [sourcePath]; returns the stored name, or null when
  /// it cannot be read (the transaction is then simply saved without a slip).
  static Future<String?> saveFile(String sourcePath) async {
    try {
      final source = File(sourcePath);
      if (!await source.exists()) return null;
      final dot = sourcePath.lastIndexOf('.');
      final name = _newName(dot < 0 ? 'jpg' : sourcePath.substring(dot + 1));
      await source.copy('${(await _dir()).path}${Platform.pathSeparator}$name');
      return name;
    } catch (_) {
      return null;
    }
  }

  static Future<String?> saveBytes(Uint8List bytes,
      {String extension = 'jpg'}) async {
    try {
      final name = _newName(extension);
      await File('${(await _dir()).path}${Platform.pathSeparator}$name')
          .writeAsBytes(bytes, flush: true);
      return name;
    } catch (_) {
      return null;
    }
  }

  /// The stored slip, or null when there is none or the file is gone.
  static Future<File?> find(String? name) async {
    if (name == null || name.isEmpty || name.contains(RegExp(r'[\/]'))) {
      return null;
    }
    try {
      final file = File('${(await _dir()).path}${Platform.pathSeparator}$name');
      return await file.exists() ? file : null;
    } catch (_) {
      return null;
    }
  }
}
