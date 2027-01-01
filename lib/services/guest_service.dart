import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'account_service.dart';
import 'home_widget_service.dart';
import 'noah_sync_service.dart';
import 'phone_first.dart';

/// Guest ID ระบุพื้นที่ข้อมูลใน Firestore ส่วนชื่อผู้ใช้เป็นชื่อแสดงผล
class GuestService {
  static const _idKey = 'guest_id';
  // The guest's recovery key: proves to the Firestore rules that a device
  // may join the workspace. Never shown on its own, never logged.
  static const _accessKey = 'guest_access_key';
  static const _keyRegisteredPrefix = 'guest_access_key_registered:';
  static const _usernameKey = 'guest_username';
  static const _legacyUpgradedKey = 'guest_legacy_upgraded';
  static const _legacyMigratedKey = 'guest_legacy_migrated';
  static const _categoriesKey = 'app_categories_list';
  static const _categoryIconsKey = 'app_category_icon_codes';
  static const _categoryColorsKey = 'app_category_color_values';
  static const _paymentsKey = 'app_payments_list';
  static const _paymentIconsKey = 'app_payment_icon_codes';
  static const _paymentColorsKey = 'app_payment_color_values';

  static const _customSettingKeys = [
    'app_payment_accounts_v2',
    'app_balance_ledger_v2',
    'app_smart_memory_v1',
    'app_category_kinds',
    'app_onboarding_completed',
    _categoriesKey,
    _categoryIconsKey,
    _categoryColorsKey,
    _paymentsKey,
    _paymentIconsKey,
    _paymentColorsKey,
  ];

  static const _idAlphabet = '0123456789abcdefghijklmnopqrstuvwxyz';

  static String? _guestId;
  static String? _username;
  static String? _key;

  static String get guestId => _guestId ?? '';

  /// What the user keeps to restore the workspace on another device: the
  /// Guest ID with its recovery key (`G-xxxx:key`). The Guest ID alone no
  /// longer opens the data.
  static String get recoveryCode {
    final key = _key;
    return key == null || key.isEmpty ? guestId : '$guestId:$key';
  }

  /// Splits a typed recovery code into the Guest ID and its key (null when
  /// only a Guest ID was typed).
  @visibleForTesting
  static ({String id, String? key}) parseRecoveryCode(String input) {
    final text = input.trim();
    final at = text.lastIndexOf(':');
    if (at > 0) {
      final key = text.substring(at + 1);
      if (RegExp(r'^[0-9a-f]{32,64}$').hasMatch(key)) {
        return (id: text.substring(0, at).trim(), key: key);
      }
    }
    return (id: text, key: null);
  }

  static String _newKey() {
    final random = Random.secure();
    return List.generate(32, (_) => random.nextInt(16).toRadixString(16))
        .join();
  }

  static String? get username => _username;

  static bool get hasActiveGuest =>
      _guestId != null && (_username ?? '').isNotEmpty;

  static String? get workspaceName =>
      AccountService.user != null ? AccountService.displayName : username;

  static bool get hasActiveWorkspace =>
      AccountService.user != null || hasActiveGuest;

  static String get guestScope => 'guest:$guestId';

  static String get workspaceScope {
    final uid = AccountService.user?.uid;
    return uid == null ? guestScope : 'member:$uid';
  }

  static String workspacePreferenceKey(String key) {
    final uid = AccountService.user?.uid;
    return uid == null ? key : 'member:$uid:$key';
  }

  static CollectionReference<Map<String, dynamic>> get _guests =>
      FirebaseFirestore.instance.collection('guests');

  static DocumentReference<Map<String, dynamic>> get activeGuestDocument {
    if (!hasActiveGuest) {
      throw StateError('Create or restore a Guest ID first.');
    }
    return _guests.doc(guestId);
  }

  static DocumentReference<Map<String, dynamic>> get activeDocument {
    final uid = AccountService.user?.uid;
    return uid == null
        ? activeGuestDocument
        : FirebaseFirestore.instance.collection('users').doc(uid);
  }

  static bool _isValidGuestId(String id) =>
      id.isNotEmpty &&
      id != '.' &&
      id != '..' &&
      !id.contains('/') &&
      !(id.startsWith('__') && id.endsWith('__'));

  /// Loads only an existing local session. A missing ID stays missing.
  static Future<void> loadSavedGuest() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(_idKey)?.trim() ?? '';
    _guestId = _isValidGuestId(id) ? id : null;
    _username = _guestId == null ? null : prefs.getString(_usernameKey)?.trim();
    _key = _guestId == null ? null : prefs.getString(_accessKey);
  }

  /// Makes sure the signed-in Firebase user may open the active guest
  /// workspace, as the Firestore rules require: signs in anonymously when
  /// nobody is signed in, then claims a workspace made before owners
  /// existed, or joins it with this device's recovery key. Best effort: an
  /// offline start keeps the cached data and tries again next time.
  static Future<void> ensureGuestAccess() async {
    if (!hasActiveGuest) return;
    try {
      // A guest made before recovery keys existed gets one now, so the code
      // shown in the app can open it elsewhere once this device owns it.
      if (_key == null || _key!.isEmpty) {
        final key = _newKey();
        await (await SharedPreferences.getInstance())
            .setString(_accessKey, key);
        _key = key;
      }
      await _ensureAccess(guestId, _key, claim: true);
    } catch (error) {
      // Only the error type and code: never ids, keys or data.
      final code = error is FirebaseException ? ' (${error.code})' : '';
      debugPrint('Guest access not confirmed: ${error.runtimeType}$code');
    }
  }

  static Future<User> _signedInUser() async {
    final auth = FirebaseAuth.instance;
    return auth.currentUser ??
        (await auth.signInAnonymously().timeout(const Duration(seconds: 10)))
            .user!;
  }

  /// True when the current user owns [id] afterwards. With [claim], a
  /// workspace that has no owners yet is taken; otherwise [key] must join.
  static Future<bool> _ensureAccess(String id, String? key,
      {required bool claim}) async {
    final user = await _signedInUser();
    final doc = _guests.doc(id);
    const options = GetOptions(source: Source.server);
    const timeout = Duration(seconds: 10);
    try {
      final snap = await doc.get(options).timeout(timeout);
      final owners = snap.data()?['owners'];
      if (owners is List && owners.contains(user.uid)) {
        await _registerKey(id, key);
        return true;
      }
      if (owners == null && claim) {
        await doc.set({
          'owners': [user.uid]
        }, SetOptions(merge: true)).timeout(timeout);
        await _registerKey(id, key);
        return true;
      }
    } on FirebaseException catch (error) {
      // Owned by other devices: the rules hide it, so try to join.
      if (error.code != 'permission-denied') rethrow;
    }
    if (key == null) return false;
    try {
      await doc.update({
        'owners': FieldValue.arrayUnion([user.uid]),
        'joinKey': key,
      }).timeout(timeout);
      return true;
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied' || error.code == 'not-found') {
        return false;
      }
      rethrow;
    }
  }

  /// Stores this device's recovery key with the workspace (once), so the
  /// code shown in the app can open it on another device.
  static Future<void> _registerKey(String id, String? key) async {
    if (key == null || key.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final flag = '$_keyRegisteredPrefix$id';
    if (prefs.getString(flag) == key) return;
    await _guests
        .doc(id)
        .collection('keys')
        .doc(key)
        .set({'createdAt': FieldValue.serverTimestamp()}).timeout(
            const Duration(seconds: 10));
    await prefs.setString(flag, key);
  }

  static String _newGuestId() {
    final timestamp =
        DateTime.now().millisecondsSinceEpoch.toRadixString(36).padLeft(8, '0');
    final random = Random.secure();
    final suffix = List.generate(
      4,
      (_) => _idAlphabet[random.nextInt(_idAlphabet.length)],
    ).join();
    return 'G-$timestamp$suffix';
  }

  /// Creates a cloud account only after the user submits the create form.
  static Future<void> createGuest(String name) async {
    final displayName = name.trim();
    if (displayName.isEmpty || hasActiveGuest) {
      throw StateError('A new Guest ID requires a name and no active session.');
    }
    final prefs = await SharedPreferences.getInstance();
    final firestore = FirebaseFirestore.instance;
    final user = await _signedInUser();
    for (var attempt = 0; attempt < 3; attempt++) {
      final doc = _guests.doc(_newGuestId());
      final created = await firestore.runTransaction<bool>((transaction) async {
        if ((await transaction.get(doc)).exists) return false;
        transaction.set(doc, {
          'username': displayName,
          'createdAt': FieldValue.serverTimestamp(),
          'owners': [user.uid],
        });
        return true;
      }, timeout: const Duration(seconds: 12));
      if (!created) continue;

      final key = _newKey();
      await _saveLocalGuest(prefs, id: doc.id, name: displayName, key: key);
      try {
        await _registerKey(doc.id, key);
      } catch (_) {
        // Registered on the next start (ensureGuestAccess).
      }
      return;
    }
    throw StateError('Could not create an unused Guest ID.');
  }

  static Future<void> _saveLocalGuest(
    SharedPreferences prefs, {
    required String id,
    required String name,
    String? key,
  }) async {
    // A newly created or explicitly restored account is never a legacy
    // migration target from a previous local session.
    await prefs.remove(_legacyUpgradedKey);
    await prefs.remove(_legacyMigratedKey);
    if (_guestId != id) {
      for (final key in _customSettingKeys) {
        await prefs.remove(key);
      }
    }
    await prefs.setString(_usernameKey, name);
    await prefs.setString(_idKey, id);
    if (key != null) {
      await prefs.setString(_accessKey, key);
    } else {
      await prefs.remove(_accessKey);
    }
    _username = name;
    _guestId = id;
    _key = key;
  }

  static Future<void> finishPendingLegacyMigration() async {
    if (!hasActiveGuest) return;
    final prefs = await SharedPreferences.getInstance();
    if (hasActiveGuest &&
        prefs.getBool(_legacyUpgradedKey) == true &&
        prefs.getBool(_legacyMigratedKey) != true) {
      await _migrateLegacyGuestData(prefs);
    }
  }

  /// คัดลอกรายการจากพื้นที่รูปแบบเก่า guests/{ชื่อผู้ใช้}/transactions
  /// มาไว้ที่ guests/{guestId}/transactions ของเครื่องนี้
  /// (คัดลอกเท่านั้น ไม่ลบของเดิม; ถ้าล้มเหลว เช่น ออฟไลน์ จะลองใหม่เปิดครั้งถัดไป)
  static Future<void> _migrateLegacyGuestData(SharedPreferences prefs) async {
    final legacyId = username!.trim().replaceAll('/', '-');
    if (!_isValidGuestId(legacyId)) return;
    try {
      final fs = FirebaseFirestore.instance;
      final guestDoc = activeGuestDocument;
      // The old name-keyed workspace is closed by the rules until a signed-in
      // device claims it; one already claimed by another device is skipped.
      if (!await _ensureAccess(legacyId, null, claim: true)) {
        await prefs.setBool(_legacyMigratedKey, true);
        return;
      }
      final existing = await guestDoc
          .collection('transactions')
          .limit(1)
          .get()
          .timeout(const Duration(seconds: 8));
      if (existing.docs.isEmpty) {
        final legacy = await fs
            .collection('guests')
            .doc(legacyId)
            .collection('transactions')
            .get()
            .timeout(const Duration(seconds: 8));
        final docs = legacy.docs;
        for (var i = 0; i < docs.length; i += 400) {
          final batch = fs.batch();
          for (final doc in docs.skip(i).take(400)) {
            batch.set(
                guestDoc.collection('transactions').doc(doc.id), doc.data());
          }
          await batch.commit().timeout(const Duration(seconds: 8));
        }
      }
      await prefs.setBool(_legacyMigratedKey, true);
    } catch (_) {}
  }

  /// ตั้งชื่อผู้ใช้ (ชื่อแสดงผลเท่านั้น ไม่กระทบพื้นที่ข้อมูล)
  static Future<void> setUsername(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty || !hasActiveGuest) return;
    final doc = activeGuestDocument;
    _username = trimmed;
    final prefs = await SharedPreferences.getInstance();
    if (!hasActiveGuest || doc.id != guestId) return;
    await prefs.setString(_usernameKey, trimmed);
    try {
      await doc.set({'username': trimmed}, SetOptions(merge: true));
    } catch (_) {}
  }

  /// Verifies an existing account with Firestore before changing the local
  /// session. A missing ID does not create a new cloud document.
  static Future<bool> restoreGuest(String input) async {
    final code = parseRecoveryCode(input);
    final id = code.id;
    if (!_isValidGuestId(id)) return false;
    // A Guest ID alone opens only a workspace no device has claimed yet;
    // otherwise the recovery code from the first device is needed.
    final key = code.key ?? _newKey();
    if (!await _ensureAccess(id, code.key, claim: true)) return false;
    const options = GetOptions(source: Source.server);
    const timeout = Duration(seconds: 8);
    final guest = _guests.doc(id);
    final profile = await guest.get(options).timeout(timeout);
    if (!profile.exists) {
      // Firestore allows an existing subcollection without a parent document.
      final existingData = await Future.wait([
        _preferencesFor(guest).get(options).then((doc) => doc.exists),
        guest
            .collection('transactions')
            .limit(1)
            .get(options)
            .then((query) => query.docs.isNotEmpty),
      ]).timeout(timeout);
      if (!existingData.contains(true)) return false;
    }

    final savedName = (profile.data()?['username'] as String?)?.trim() ?? '';
    final prefs = await SharedPreferences.getInstance();
    await _saveLocalGuest(prefs,
        id: id, name: savedName.isEmpty ? id : savedName, key: key);
    try {
      await _registerKey(id, key);
    } catch (_) {}
    return true;
  }

  static DocumentReference<Map<String, dynamic>> _preferencesFor(
    DocumentReference<Map<String, dynamic>> guest,
  ) =>
      guest.collection('settings').doc('preferences');

  /// The guest's own settings as stored on this phone, whoever is signed
  /// in (guest keys are not scoped; an account's are).
  static Future<Map<String, String>> localGuestSettings() async {
    if (!hasActiveGuest) return {};
    final prefs = await SharedPreferences.getInstance();
    return {
      for (final key in _customSettingKeys)
        if (prefs.getString(key) case final String v) key: v,
    };
  }

  /// The active workspace's settings on this phone (categories, payment
  /// accounts, smart memory...), for "download my data". Only these keys:
  /// never the Guest ID, its recovery key or the sign-in.
  static Future<Map<String, Object?>> exportableSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final out = <String, Object?>{};
    for (final key in _customSettingKeys) {
      final raw = prefs.getString(workspacePreferenceKey(key));
      if (raw == null) continue;
      try {
        out[key] = jsonDecode(raw);
      } catch (_) {
        out[key] = raw;
      }
    }
    return out;
  }

  /// Saves local category and payment preferences for the active workspace.
  static Future<void> saveCustomSettings() async {
    if (!hasActiveWorkspace) return;
    final scope = workspaceScope;
    final workspace = activeDocument;
    final prefs = await SharedPreferences.getInstance();
    if (!hasActiveWorkspace || workspaceScope != scope) return;
    final values = <String, String>{};
    for (final key in _customSettingKeys) {
      final value = prefs.getString(workspacePreferenceKey(key));
      if (value != null) values[key] = value;
    }
    try {
      await handOver(
        _preferencesFor(workspace).set({
          'values': values,
          'updatedAt': FieldValue.serverTimestamp(),
        }),
        onRefused: (_) {},
      );
    } catch (_) {
      // Local preferences remain available and will be synced on a later save.
    }
  }

  /// Restores the active workspace's category and payment preferences locally.
  /// The page may be in use already: what the user changes on this phone in
  /// the meantime is kept.
  static Future<void> restoreCustomSettings() async {
    if (!hasActiveWorkspace) return;
    final scope = workspaceScope;
    final workspace = activeDocument;
    final prefs = await SharedPreferences.getInstance();
    Map<String, String?> here() => {
          for (final key in _customSettingKeys)
            key: prefs.getString(workspacePreferenceKey(key)),
        };
    final before = here();
    try {
      final doc = await _preferencesFor(workspace)
          .get()
          .timeout(const Duration(seconds: 8));
      final values = doc.data()?['values'];
      if (values is! Map || !hasActiveWorkspace || workspaceScope != scope) {
        return;
      }
      final take = settingsToTake(before: before, now: here(), cloud: {
        for (final key in _customSettingKeys)
          key: values[key] is String ? values[key] as String : null,
      });
      for (final MapEntry(:key, :value) in take.entries) {
        if (!hasActiveWorkspace || workspaceScope != scope) return;
        final localKey = workspacePreferenceKey(key);
        if (value != null) {
          await prefs.setString(localKey, value);
        } else {
          await prefs.remove(localKey);
        }
      }
    } catch (_) {
      // Offline users continue using the locally cached preferences.
    }
  }

  /// The workspace whose entries were all on this phone at least once. From
  /// then on the page opens with them and not with the network.
  static const _entriesHereKey = 'entries_on_phone';

  static Future<void> markEntriesOnPhone() async {
    if (!hasActiveWorkspace) return;
    final scope = workspaceScope;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_entriesHereKey) != scope) {
      await prefs.setString(_entriesHereKey, scope);
    }
  }

  /// The entries as this phone last had them, or null when it does not have
  /// them (a first opening, or a browser, which keeps none).
  static Future<QuerySnapshot?> entriesOnPhone() async {
    if (!hasActiveWorkspace) return null;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_entriesHereKey) != workspaceScope) return null;
    try {
      final kept = await activeDocument
          .collection('transactions')
          .orderBy('date', descending: true)
          .get(const GetOptions(source: Source.cache))
          .timeout(const Duration(seconds: 3));
      return kept.docs.isEmpty ? null : kept;
    } catch (error) {
      debugPrint('Entries on the phone not read: ${error.runtimeType}');
      return null;
    }
  }

  /// Permanently deletes the active Guest's cloud data and local session.
  /// Local identity is retained if any Firestore operation fails so the user
  /// can retry the deletion.
  static Future<void> deleteCurrentGuest() async {
    if (!hasActiveGuest) {
      throw StateError('An active Guest ID is required for deletion.');
    }

    final id = guestId;
    final guest = _guests.doc(id);
    final transactions = guest.collection('transactions');
    const batchSize = 400;

    while (true) {
      final page = await transactions.limit(batchSize).get();
      if (page.docs.isEmpty) break;

      final batch = FirebaseFirestore.instance.batch();
      for (final transaction in page.docs) {
        batch.delete(transaction.reference);
      }
      await batch.commit();
    }

    final keys = await guest.collection('keys').get();
    for (final key in keys.docs) {
      await key.reference.delete();
    }
    await _preferencesFor(guest).delete();
    await guest.delete();

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_idKey);
    await prefs.remove(_usernameKey);
    await prefs.remove(_accessKey);
    await prefs.remove(_legacyUpgradedKey);
    await prefs.remove(_legacyMigratedKey);
    for (final key in _customSettingKeys) {
      await prefs.remove(key);
    }

    if (_guestId == id) {
      _guestId = null;
      _username = null;
      _key = null;
    }

    // The data is gone; the phone's anonymous sign-in that owned it goes
    // too, so nothing of this guest is left behind in Firebase Auth.
    await dropAnonymousSignIn(
        FirebaseAuth.instance.currentUser, FirebaseAuth.instance.signOut);
  }

  /// Deletes [user] when it is an anonymous (guest) sign-in, and signs out
  /// whatever happens. An email account is never touched here. Another
  /// guest this phone used before can still be opened with its recovery
  /// code, which signs in again and joins it.
  @visibleForTesting
  static Future<void> dropAnonymousSignIn(
      User? user, Future<void> Function() signOut) async {
    if (user == null || !user.isAnonymous) return;
    try {
      await user.delete();
    } catch (error) {
      // Only the error type and code: never ids or tokens.
      final code = error is FirebaseException ? ' (${error.code})' : '';
      debugPrint('Guest sign-in not deleted: ${error.runtimeType}$code');
    }
    try {
      await signOut();
    } catch (_) {}
  }

  /// Ends the current local guest session without deleting its cloud data.
  /// The previous data can be restored later with its Guest ID.
  static Future<void> signOut() async {
    // Nothing of this guest stays on the home screen.
    await HomeWidgetService.clear();
    await NoahSyncService.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_idKey);
    await prefs.remove(_usernameKey);
    await prefs.remove(_accessKey);
    await prefs.remove(_legacyUpgradedKey);
    await prefs.remove(_legacyMigratedKey);
    for (final key in _customSettingKeys) {
      await prefs.remove(key);
    }
    _guestId = null;
    _username = null;
    _key = null;
  }
}
