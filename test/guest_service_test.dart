import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/services/guest_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('opening without a Guest ID does not create one', () async {
    SharedPreferences.setMockInitialValues(
        {'guest_username': 'Old display name'});

    await GuestService.loadSavedGuest();
    await GuestService.saveCustomSettings();
    await GuestService.setUsername('Unconfirmed name');

    expect(GuestService.hasActiveGuest, isFalse);
    expect(GuestService.guestId, isEmpty);
    expect(() => GuestService.activeGuestDocument, throwsStateError);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('guest_id'), isFalse);
    expect(prefs.getString('guest_username'), 'Old display name');
  });

  test('an existing local session loads without contacting Firestore',
      () async {
    SharedPreferences.setMockInitialValues({
      'guest_id': 'G-saved123',
      'guest_username': 'KeepTang',
    });

    await GuestService.loadSavedGuest();

    expect(GuestService.hasActiveGuest, isTrue);
    expect(GuestService.guestId, 'G-saved123');
    expect(GuestService.username, 'KeepTang');

    await GuestService.signOut();
    await GuestService.loadSavedGuest();
    expect(GuestService.hasActiveGuest, isFalse);
    expect(GuestService.guestId, isEmpty);
  });

  test('invalid restore input leaves the local guest session empty', () async {
    SharedPreferences.setMockInitialValues({});
    await GuestService.loadSavedGuest();

    for (final id in ['', '  ', '..', 'guests/other']) {
      expect(await GuestService.restoreGuest(id), isFalse);
    }

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('guest_id'), isFalse);
    expect(GuestService.hasActiveGuest, isFalse);
  });

  group('recovery code (SEC-AUTH-GUEST)', () {
    const key = '0123456789abcdef0123456789abcdef';

    test('splits a full code into the Guest ID and its key', () {
      final code = GuestService.parseRecoveryCode('  G-mv6xkyk42xu5:$key ');
      expect(code.id, 'G-mv6xkyk42xu5');
      expect(code.key, key);
    });

    test('a bare Guest ID has no key', () {
      final code = GuestService.parseRecoveryCode('G-mv6xkyk42xu5');
      expect(code.id, 'G-mv6xkyk42xu5');
      expect(code.key, isNull);
    });

    test('a short or non-hex tail is not taken as a key', () {
      expect(GuestService.parseRecoveryCode('name:abc').key, isNull);
      expect(GuestService.parseRecoveryCode('G-1:${'z' * 32}').key, isNull);
      expect(GuestService.parseRecoveryCode('G-1:${'z' * 32}').id,
          'G-1:${'z' * 32}');
    });

    test('the saved key is restored with the session and shown in the code',
        () async {
      SharedPreferences.setMockInitialValues({
        'guest_id': 'G-abc',
        'guest_username': 'Alice',
        'guest_access_key': key,
      });
      await GuestService.loadSavedGuest();
      expect(GuestService.recoveryCode, 'G-abc:$key');
    });

    test('signing out forgets the key', () async {
      SharedPreferences.setMockInitialValues({
        'guest_id': 'G-abc',
        'guest_username': 'Alice',
        'guest_access_key': key,
      });
      await GuestService.loadSavedGuest();
      await GuestService.signOut();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('guest_access_key'), isFalse);
      expect(GuestService.recoveryCode, isEmpty);
    });
  });

  test('the upgrade reads the guest\'s own settings from this phone', () async {
    // Accounts set up on the phone that never reached the cloud must still
    // move to the email account; another account's keys are not the
    // guest's.
    SharedPreferences.setMockInitialValues({
      'guest_id': 'G-saved123',
      'guest_username': 'KeepTang',
      'app_payment_accounts_v2': '[{"id":"a1"}]',
      'app_categories_list': '["food"]',
      'member:u1:app_payment_accounts_v2': '[{"id":"other"}]',
      'unrelated_key': 'x',
    });
    await GuestService.loadSavedGuest();
    final local = await GuestService.localGuestSettings();
    expect(local, {
      'app_payment_accounts_v2': '[{"id":"a1"}]',
      'app_categories_list': '["food"]',
    });
  });

  test('no guest on this phone means no guest settings to move', () async {
    SharedPreferences.setMockInitialValues(
        {'app_payment_accounts_v2': '[{"id":"a1"}]'});
    await GuestService.loadSavedGuest();
    expect(await GuestService.localGuestSettings(), isEmpty);
  });

  group('deleting a guest also removes its anonymous sign-in', () {
    test('an anonymous sign-in is deleted, then signed out', () async {
      final user = _FakeUser(anonymous: true);
      var signedOut = 0;
      await GuestService.dropAnonymousSignIn(user, () async => signedOut++);
      expect(user.deleted, 1);
      expect(signedOut, 1);
    });

    test('an email account is never deleted or signed out here', () async {
      final user = _FakeUser(anonymous: false);
      var signedOut = 0;
      await GuestService.dropAnonymousSignIn(user, () async => signedOut++);
      expect(user.deleted, 0);
      expect(signedOut, 0);
    });

    test('if Firebase refuses the delete, the phone still signs out', () async {
      final user = _FakeUser(anonymous: true, fail: true);
      var signedOut = 0;
      await GuestService.dropAnonymousSignIn(user, () async => signedOut++);
      expect(signedOut, 1);
    });

    test('deleteCurrentGuest ends by dropping the sign-in', () {
      final src = File('lib/services/guest_service.dart').readAsStringSync();
      final start = src.indexOf('static Future<void> deleteCurrentGuest()');
      final end = src.indexOf('static Future<void> dropAnonymousSignIn(');
      expect(start, greaterThan(0));
      final body = src.substring(start, end);
      expect(body, contains('dropAnonymousSignIn('));
      // Only after the cloud data is gone.
      expect(body.indexOf('await guest.delete();'),
          lessThan(body.indexOf('dropAnonymousSignIn(')));
    });

    test('nobody signed in: nothing happens', () async {
      var signedOut = 0;
      await GuestService.dropAnonymousSignIn(null, () async => signedOut++);
      expect(signedOut, 0);
    });
  });
}

class _FakeUser extends Fake implements User {
  _FakeUser({required this.anonymous, this.fail = false});

  final bool anonymous;
  final bool fail;
  int deleted = 0;

  @override
  bool get isAnonymous => anonymous;

  @override
  Future<void> delete() async {
    if (fail) {
      throw FirebaseAuthException(code: 'requires-recent-login');
    }
    deleted++;
  }
}
