import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/services/phone_first.dart';

/// The app is used on buses and in lifts: nothing that is on the phone waits
/// for the network, neither opening the app nor saving an entry.
void main() {
  group('opening', () {
    test('with everything on the phone nothing else is waited for', () async {
      final answer = Completer<void>();
      var asked = false;
      final opened = await Opening<String>(
        onPhone: () async => 'entries',
        confirm: () {
          asked = true;
          return answer.future;
        },
        fromCloud: () async => fail('the phone has them'),
      ).open();
      expect(opened.data, 'entries');
      expect(asked, isTrue, reason: 'the network is asked all the same');
      var ready = false;
      unawaited(opened.ready.then((_) => ready = true));
      await Future<void>.delayed(Duration.zero);
      expect(ready, isFalse);
      answer.complete();
      await Future<void>.delayed(Duration.zero);
      expect(ready, isTrue);
    });

    test('a first opening asks for the right to read, then reads', () async {
      final order = <String>[];
      final opened = await Opening<String>(
        onPhone: () async => null,
        confirm: () async => order.add('confirm'),
        fromCloud: () async {
          order.add('read');
          return 'entries';
        },
      ).open();
      expect(order, ['confirm', 'read']);
      expect(opened.data, 'entries');
    });

    test('without a phone copy and without a network there is nothing',
        () async {
      final opened = await Opening<String>(
        onPhone: () async => null,
        confirm: () async {},
        fromCloud: () async => null,
      ).open();
      expect(opened.data, isNull);
    });
  });

  group('handing a change over', () {
    test('is done at once, though the server never answers', () async {
      await handOver(Completer<void>().future,
              browser: false, onRefused: (_) => fail('nobody refused'))
          .timeout(const Duration(milliseconds: 100));
    });

    test('a refusal that comes later is told', () async {
      final server = Completer<void>();
      Object? told;
      await handOver(server.future,
          browser: false, onRefused: (error) => told = error);
      expect(told, isNull);
      server.completeError('permission-denied');
      await Future<void>.delayed(Duration.zero);
      expect(told, 'permission-denied');
    });

    test('a browser waits for the answer, but not for long', () async {
      final server = Completer<void>();
      var done = false;
      final over = handOver(server.future,
              browser: true,
              inBrowser: const Duration(milliseconds: 40),
              onRefused: (_) {})
          .then((_) => done = true);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(done, isFalse);
      await over.timeout(const Duration(seconds: 1));
      expect(done, isTrue);
    });

    test('in a browser a quick refusal reaches the one who saved', () async {
      await expectLater(
          handOver(Future<void>.error('permission-denied'),
              browser: true, onRefused: (_) => fail('told twice')),
          throwsA('permission-denied'));
    });
  });

  group('listening', () {
    test('a refusal before the right to read is confirmed is tried again',
        () async {
      final ready = Completer<void>();
      var turns = 0;
      final seen = <Object>[];
      final sub = listenWhenAllowed<String>(
        () => ++turns == 1
            ? Stream<String>.error('permission-denied')
            : Stream.value('entries'),
        ready: ready.future,
      ).listen(seen.add, onError: (Object e) => seen.add('error $e'));
      await Future<void>.delayed(Duration.zero);
      expect(seen, isEmpty, reason: 'not an error yet');
      ready.complete();
      await Future<void>.delayed(Duration.zero);
      expect(seen, ['entries']);
      expect(turns, 2);
      await sub.cancel();
    });

    test('a second refusal is the answer', () async {
      final seen = <Object>[];
      final sub = listenWhenAllowed<String>(
        () => Stream<String>.error('permission-denied'),
        ready: Future.value(),
      ).listen(seen.add, onError: (Object e) => seen.add('error $e'));
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(seen, ['error permission-denied']);
      await sub.cancel();
    });

    test('nobody listening any more: nothing is started again', () async {
      final ready = Completer<void>();
      var turns = 0;
      final sub = listenWhenAllowed<String>(
        () {
          turns++;
          return Stream<String>.error('permission-denied');
        },
        ready: ready.future,
      ).listen((_) {}, onError: (Object _) {});
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      ready.complete();
      await Future<void>.delayed(Duration.zero);
      expect(turns, 1);
    });
  });

  test('a setting changed here while the cloud was asked stays', () {
    final take = settingsToTake(
      before: {'categories': 'food', 'payments': 'cash', 'icons': 'a'},
      now: {'categories': 'food, travel', 'payments': 'cash', 'icons': 'a'},
      cloud: {'categories': 'food', 'payments': 'cash, bank', 'icons': null},
    );
    expect(take, {'payments': 'cash, bank', 'icons': null});
  });
}
