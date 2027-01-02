import 'dart:async';

import 'package:flutter/foundation.dart';

/// What a page opens with. Everything the user has is on the phone once it
/// was there in full, so the phone is asked first and the network while the
/// page is already in use. A first opening has to wait for the network.
class Opening<T extends Object> {
  const Opening({
    required this.onPhone,
    required this.confirm,
    required this.fromCloud,
  });

  /// All of it from the phone, or null where the phone does not have all.
  final Future<T?> Function() onPhone;

  /// What only the network can say: that this phone may still open the data,
  /// and settings changed on another device.
  final Future<void> Function() confirm;
  final Future<T?> Function() fromCloud;

  /// [Opened.ready] ends when [confirm] has.
  Future<Opened<T>> open() async {
    final kept = await onPhone();
    if (kept != null) return Opened(kept, confirm());
    await confirm();
    return Opened(await fromCloud(), Future.value());
  }
}

class Opened<T extends Object> {
  const Opened(this.data, this.ready);
  final T? data;
  final Future<void> ready;
}

/// Hands a change over without keeping the user waiting.
///
/// Firestore has it on the phone at once, and the page shows it at once; the
/// server gets it as soon as there is a connection, even after a restart. Its
/// future, though, ends only when the server has answered: waiting for it
/// keeps a "save" button turning on a slow line, and for ever without one.
///
/// A browser keeps the change only while the page is open, so there it waits
/// for the answer, but no longer than [inBrowser].
///
/// A refusal that comes in time is thrown to the caller. A later one goes to
/// [onRefused], because the change is then taken back.
Future<void> handOver(
  Future<void> change, {
  required void Function(Object error) onRefused,
  bool browser = kIsWeb,
  Duration inBrowser = const Duration(seconds: 3),
}) async {
  var left = false;
  final answered = change.then<Object?>((_) => null, onError: (Object error) {
    if (left) onRefused(error);
    return error;
  });
  if (browser) {
    final error = await Future.any<Object?>([
      answered,
      Future.delayed(inBrowser),
    ]);
    left = true;
    if (error != null) throw error;
    return;
  }
  left = true;
}

/// Listens at once. On the phone-first way in, the right to read may not be
/// confirmed yet, and a refused listener is over for good: after the first
/// error it listens once more, when [ready] has ended.
Stream<T> listenWhenAllowed<T>(
  Stream<T> Function() listen, {
  required Future<void> ready,
}) {
  late final StreamController<T> out;
  StreamSubscription<T>? current;
  var again = false;
  void start() {
    current = listen().listen(
      out.add,
      onError: (Object error, StackTrace stack) {
        if (again) {
          out.addError(error, stack);
          return;
        }
        again = true;
        unawaited(current?.cancel());
        void retry() {
          if (out.hasListener) start();
        }

        ready.then((_) => retry(), onError: (Object _) => retry());
      },
    );
  }

  out = StreamController<T>(
    onListen: start,
    onCancel: () => current?.cancel(),
  );
  return out.stream;
}

/// The settings that came from the cloud, as far as they may be written over
/// the ones on the phone: one changed here since [before] was read is newer
/// than what the cloud had.
Map<String, String?> settingsToTake({
  required Map<String, String?> before,
  required Map<String, String?> now,
  required Map<String, String?> cloud,
}) =>
    {
      for (final key in cloud.keys)
        if (now[key] == before[key] && cloud[key] != now[key]) key: cloud[key],
    };
