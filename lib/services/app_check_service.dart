import 'dart:async';

import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';

/// Firebase App Check: each request to Firebase carries a short-lived token
/// proving it comes from the real KeepTang on a real phone (Google Play
/// Integrity), not from a script or a copied app.
///
/// Until enforcement is switched on in the Firebase console this only
/// measures: a phone that cannot prove itself (emulator, rooted, no Google
/// Play services) keeps working. Debug builds use the debug provider, whose
/// token is printed to logcat and has to be added in the console by hand;
/// no token is ever written into the code.
class AppCheckService {
  AppCheckService._();

  static AndroidAppCheckProvider providerFor({required bool release}) => release
      ? const AndroidPlayIntegrityProvider()
      : const AndroidDebugProvider();

  /// Call once, after Firebase.initializeApp and before the first request.
  /// Never throws and never holds up the start of the app for long.
  static Future<void> start({bool release = kReleaseMode}) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await FirebaseAppCheck.instance
          .activate(providerAndroid: providerFor(release: release))
          .timeout(const Duration(seconds: 5));
    } catch (error) {
      // Only the error type: never tokens.
      debugPrint('App Check not started: ${error.runtimeType}');
    }
  }
}
