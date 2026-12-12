import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'release_notes.dart';
import 'update_service.dart';

/// What the bell can tell about.
enum NoticeKind {
  /// A new version whose notes name a security fix.
  securityUpdate,

  /// Slips already read and waiting in the slip inbox, not yet saved: money
  /// that happened but is not in the books.
  slipsWaiting,

  /// Photos taken since auto scan last looked: there may be new slips.
  newPhotos,

  /// A new version of the app.
  update,
}

class AppNotice {
  const AppNotice({
    required this.kind,
    required this.id,
    this.count = 0,
    this.release,
  });

  final NoticeKind kind;

  /// Changes whenever the notice says something new, so the red dot comes
  /// back for it ("slips:3" after "slips:2", "update:1.5.10").
  final String id;
  final int count;
  final AppRelease? release;
}

/// The bell's list and its red dot. Order of importance, highest first:
///
///  1. a security update: it protects the user's data;
///  2. slips waiting to be saved: money already spent or received is not in
///     the books yet;
///  3. new photos that may be slips: likely new money to record;
///  4. any other update: useful, but nothing is wrong without it.
class NoticeService {
  NoticeService._();

  static const _seenKey = 'notice_seen_ids';

  static final ValueNotifier<List<AppNotice>> notices = ValueNotifier(const []);
  static final ValueNotifier<bool> unread = ValueNotifier(false);

  static int _slipsWaiting = 0;
  static int _newPhotos = 0;
  static DateTime? _photosSince;
  static AppRelease? _update;

  /// The notices for the given state, most important first.
  @visibleForTesting
  static List<AppNotice> build({
    required int slipsWaiting,
    required int newPhotos,
    DateTime? photosSince,
    AppRelease? update,
  }) {
    final list = <AppNotice>[
      if (slipsWaiting > 0)
        AppNotice(
            kind: NoticeKind.slipsWaiting,
            id: 'slips:$slipsWaiting',
            count: slipsWaiting),
      if (newPhotos > 0)
        AppNotice(
            kind: NoticeKind.newPhotos,
            id: 'photos:${photosSince?.toIso8601String() ?? ''}:$newPhotos',
            count: newPhotos),
      if (update != null)
        AppNotice(
            kind: ReleaseNotes.hasSecurity(update.notes)
                ? NoticeKind.securityUpdate
                : NoticeKind.update,
            id: 'update:${update.version}',
            release: update),
    ];
    list.sort((a, b) => a.kind.index.compareTo(b.kind.index));
    return list;
  }

  static Future<void> setSlips(
      {required int waiting, required int newPhotos, DateTime? since}) async {
    _slipsWaiting = waiting;
    _newPhotos = newPhotos;
    _photosSince = since;
    await _publish();
  }

  static Future<void> setUpdate(AppRelease? release) async {
    _update = release;
    await _publish();
  }

  static Future<void> _publish() async {
    final list = build(
      slipsWaiting: _slipsWaiting,
      newPhotos: _newPhotos,
      photosSince: _photosSince,
      update: _update,
    );
    notices.value = list;
    final seen = await _seen();
    unread.value = list.any((n) => !seen.contains(n.id));
  }

  /// Opening the bell: everything in it counts as seen.
  static Future<void> markAllSeen() async {
    final ids = notices.value.map((n) => n.id).toList();
    try {
      // Only the current ids: the list never grows without end.
      await (await SharedPreferences.getInstance())
          .setStringList(_seenKey, ids);
    } catch (_) {}
    unread.value = false;
  }

  static Future<Set<String>> _seen() async {
    try {
      return ((await SharedPreferences.getInstance()).getStringList(_seenKey) ??
              const <String>[])
          .toSet();
    } catch (_) {
      return const {};
    }
  }

  @visibleForTesting
  static void reset() {
    _slipsWaiting = 0;
    _newPhotos = 0;
    _photosSince = null;
    _update = null;
    notices.value = const [];
    unread.value = false;
  }
}
