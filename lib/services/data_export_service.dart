import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:intl/intl.dart';

import '../utils/l10n.dart';
import 'account_service.dart';
import '../models/transaction_model.dart';
import 'guest_service.dart';

enum ExportFormat { csv, json }

enum ExportResult { saved, cancelled, failed }

/// "Download my data": every transaction of the active workspace (trash
/// included) as a spreadsheet (CSV) or as a full copy (JSON) with the
/// workspace's settings. The user picks where the file goes; nothing is
/// sent anywhere. The Guest ID, its recovery key and sign-in details are
/// never written to the file.
class DataExport {
  DataExport._();

  static const _channel = MethodChannel('keeptang/export');

  /// Bumped when the JSON layout changes in a way a reader must know.
  static const jsonVersion = 1;

  // ------------------------------------------------------------ building

  /// A JSON-safe copy of a Firestore value (timestamps become ISO text).
  static Object? plain(Object? value) {
    if (value is Timestamp) return value.toDate().toIso8601String();
    if (value is DateTime) return value.toIso8601String();
    if (value is DocumentReference) return value.path;
    if (value is GeoPoint) {
      return {'latitude': value.latitude, 'longitude': value.longitude};
    }
    if (value is Map) {
      return {for (final e in value.entries) '${e.key}': plain(e.value)};
    }
    if (value is Iterable) return [for (final v in value) plain(v)];
    return value;
  }

  /// Text that a spreadsheet would run as a formula (=, +, -, @, tab, CR)
  /// gets a leading apostrophe, so opening the file never runs anything.
  static String safeText(String text) =>
      RegExp(r'^[=+\-@\t\r]').hasMatch(text) ? "'$text" : text;

  static String _cell(String text) => RegExp(r'[",\r\n]').hasMatch(text)
      ? '"${text.replaceAll('"', '""')}"'
      : text;

  static String _date(Object? raw) {
    final text = '${raw ?? ''}';
    final date = DateTime.tryParse(text);
    return date == null ? text : DateFormat('yyyy-MM-dd HH:mm').format(date);
  }

  static String _amount(Object? raw) =>
      raw is num ? raw.toStringAsFixed(2) : '${raw ?? ''}';

  static bool _yes(Object? raw) => raw == true || raw == 1;

  /// One row per transaction, newest first. Starts with a byte order mark
  /// so Excel reads the Thai text as UTF-8.
  static String toCsv(List<Map<String, dynamic>> rows) {
    final header = [
      'exportColDate',
      'exportColType',
      'exportColTitle',
      'exportColAmount',
      'exportColCategory',
      'exportColAccount',
      'exportColReference',
      'exportColHidden',
      'exportColTrash',
      'exportColTransfer',
      'exportColId',
    ].map(T.get).toList();
    final lines = <String>[header.map(_cell).join(',')];
    for (final row in rows) {
      final expense = _yes(row['isExpense']);
      final cells = [
        _date(row['date']),
        T.get(expense ? 'expense' : 'income'),
        safeText('${row['title'] ?? ''}'),
        _amount(row['amount']),
        safeText('${row['category'] ?? ''}'),
        safeText('${row['paymentMethod'] ?? ''}'),
        safeText('${row['referenceNumber'] ?? row['transactionNo'] ?? ''}'),
        _yes(row['hiddenFromDashboard']) ? T.get('exportYes') : '',
        TransactionModel.inTrash(row) ? T.get('exportYes') : '',
        safeText('${row['transferId'] ?? ''}'),
        safeText('${row['id'] ?? ''}'),
      ];
      lines.add(cells.map(_cell).join(','));
    }
    return '﻿${lines.join('\r\n')}\r\n';
  }

  /// Everything, as stored, plus the settings: for keeping or moving.
  static String toJson({
    required List<Map<String, dynamic>> rows,
    required Map<String, Object?> settings,
    required DateTime exportedAt,
    required bool account,
  }) =>
      const JsonEncoder.withIndent('  ').convert({
        'app': 'KeepTang',
        'format': jsonVersion,
        'exportedAt': exportedAt.toIso8601String(),
        'workspace': account ? 'account' : 'guest',
        'transactionCount': rows.length,
        'transactions': [for (final r in rows) plain(r)],
        'settings': plain(settings),
      });

  static String fileName(ExportFormat format, DateTime at) =>
      'keeptang-${DateFormat('yyyy-MM-dd-HHmm').format(at)}.${format.name}';

  static String mime(ExportFormat format) =>
      format == ExportFormat.csv ? 'text/csv' : 'application/json';

  /// Newest first; entries without a readable date go last.
  static List<Map<String, dynamic>> sortRows(
      Iterable<Map<String, dynamic>> rows) {
    final list = rows.toList();
    DateTime when(Map<String, dynamic> r) =>
        DateTime.tryParse('${r['date']}') ?? DateTime(0);
    list.sort((a, b) => when(b).compareTo(when(a)));
    return list;
  }

  // ------------------------------------------------------------- running

  /// Reads the workspace, builds the file and asks Android where to save
  /// it. Works offline from the local copy.
  static Future<ExportResult> run(ExportFormat format) async {
    try {
      final snap =
          await GuestService.activeDocument.collection('transactions').get();
      final rows = sortRows(snap.docs.map((d) => {...d.data(), 'id': d.id}));
      final now = DateTime.now();
      final text = format == ExportFormat.csv
          ? toCsv(rows)
          : toJson(
              rows: rows,
              settings: await GuestService.exportableSettings(),
              exportedAt: now,
              account: AccountService.user != null,
            );
      return await save(fileName(format, now), mime(format),
          Uint8List.fromList(utf8.encode(text)));
    } catch (error) {
      // Only the error type: never ids or data.
      debugPrint('Export failed: ${error.runtimeType}');
      return ExportResult.failed;
    }
  }

  /// Opens Android's "save as" screen; the bytes go only where the user
  /// chooses. A browser downloads the file, to its own download folder.
  static Future<ExportResult> save(
      String name, String mime, Uint8List bytes) async {
    try {
      if (kIsWeb) {
        await XFile.fromData(bytes, name: name, mimeType: mime).saveTo(name);
        return ExportResult.saved;
      }
      final saved = await _channel.invokeMethod<bool>(
          'save', {'name': name, 'mime': mime, 'bytes': bytes});
      return saved == true ? ExportResult.saved : ExportResult.cancelled;
    } on MissingPluginException {
      return ExportResult.failed;
    } on PlatformException {
      return ExportResult.failed;
    }
  }
}
