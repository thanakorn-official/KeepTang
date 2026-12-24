import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'home_widget_service.dart';
import 'noah_sync_service.dart';
import 'member_data_service.dart';

class AccountService {
  AccountService._();

  static const _preferAccountKey = 'prefer_email_account';
  static const _pendingNewAccountKey = 'onboarding_pending_new_account_uid';
  static User? _user;

  static User? get user => _user;

  static String get displayName {
    final name = _user?.displayName?.trim();
    if (name != null && name.isNotEmpty) return name;
    return _user?.email?.split('@').first ?? '';
  }

  static Future<void> restoreSession() async {
    final user = await FirebaseAuth.instance
        .authStateChanges()
        .first
        .timeout(const Duration(seconds: 8));
    // The anonymous user behind a guest workspace (see GuestService) is not
    // an email account: the app stays in guest mode for it.
    _user = user != null && !user.isAnonymous ? user : null;
  }

  static Future<bool> prefersAccount() async =>
      (await SharedPreferences.getInstance()).getBool(_preferAccountKey) ??
      false;

  static Future<void> continueAsGuest() async {
    await (await SharedPreferences.getInstance()).remove(_preferAccountKey);
  }

  static Future<void> signIn(String email, String password) async {
    final credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
    _user = credential.user;
  }

  static Future<void> register(String email, String password) async {
    final credential =
        await FirebaseAuth.instance.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    _user = credential.user;
    // Remember that this account was created by the setup flow, so quitting
    // before setup finishes can remove it again.
    if (_user != null) {
      await (await SharedPreferences.getInstance())
          .setString(_pendingNewAccountKey, _user!.uid);
    }
  }

  /// True when the signed-in account was registered by an onboarding run
  /// that has not finished yet.
  static Future<bool> isPendingNewAccount() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid ?? _user?.uid;
      if (uid == null) return false;
      return (await SharedPreferences.getInstance())
              .getString(_pendingNewAccountKey) ==
          uid;
    } catch (_) {
      return false;
    }
  }

  static Future<void> confirmNewAccount() async =>
      (await SharedPreferences.getInstance()).remove(_pendingNewAccountKey);

  /// Removes an account that was created during setup but never finished:
  /// its Firestore data, local scoped preferences and the Auth user itself.
  /// Throws if the Auth user could not be deleted (the caller keeps state).
  static Future<void> discardPendingNewAccount() async {
    final user = FirebaseAuth.instance.currentUser ?? _user;
    if (user == null || !await isPendingNewAccount()) return;
    try {
      await MemberDataService.deleteForUser(user.uid);
    } catch (_) {
      // Nothing may have been written yet; the Auth user is what matters.
    }
    await user.delete();
    final preferences = await SharedPreferences.getInstance();
    final prefix = 'member:${user.uid}:';
    for (final key in preferences.getKeys().toList()) {
      if (key.startsWith(prefix)) await preferences.remove(key);
    }
    await preferences.remove(_pendingNewAccountKey);
    await preferences.remove(_preferAccountKey);
    _user = null;
  }

  static Future<void> sendPasswordReset(String email, String language) async {
    final auth = FirebaseAuth.instance;
    await auth.setLanguageCode(language);
    try {
      await auth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (error) {
      // Return the same confirmation whether or not the email has an account.
      if (error.code != 'user-not-found') rethrow;
    }
  }

  static Future<void> updateDisplayName(String name) async {
    await _user?.updateDisplayName(name);
    _user = FirebaseAuth.instance.currentUser;
  }

  static Future<void> changeEmail(String email, String password) async {
    final user = _currentEmailUser();
    await user.reauthenticateWithCredential(
      EmailAuthProvider.credential(email: user.email!, password: password),
    );
    await user.verifyBeforeUpdateEmail(email.trim());
  }

  static Future<void> deleteCurrentAccount(String password) async {
    final user = _currentEmailUser();
    await user.reauthenticateWithCredential(
      EmailAuthProvider.credential(email: user.email!, password: password),
    );
    await MemberDataService.deleteForUser(user.uid);
    await HomeWidgetService.clear();
    await NoahSyncService.clear();

    final preferences = await SharedPreferences.getInstance();
    final accountPrefix = 'member:${user.uid}:';
    for (final key in preferences.getKeys()) {
      if (key.startsWith(accountPrefix)) {
        await preferences.remove(key);
      }
    }

    try {
      await user.delete();
    } on FirebaseAuthException catch (error) {
      throw AccountDeletionAfterDataRemovalException(error);
    }
    _user = null;
  }

  static User _currentEmailUser() {
    final user = FirebaseAuth.instance.currentUser ?? _user;
    if (user == null || user.email == null) {
      throw FirebaseAuthException(
        code: 'no-current-user',
        message: 'A signed-in email account is required.',
      );
    }
    final hasPasswordProvider =
        user.providerData.any((provider) => provider.providerId == 'password');
    if (!hasPasswordProvider) {
      throw FirebaseAuthException(
        code: 'unsupported-provider',
        message: 'This account cannot be reauthenticated with a password.',
      );
    }
    return user;
  }

  static Future<void> signOut() async {
    // Nothing of this account stays on the home screen.
    await HomeWidgetService.clear();
    await NoahSyncService.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_preferAccountKey, true);
    await FirebaseAuth.instance.signOut();
    _user = null;
  }
}

class AccountDeletionAfterDataRemovalException implements Exception {
  const AccountDeletionAfterDataRemovalException(this.authError);

  final FirebaseAuthException authError;
}
