import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'services/app_check_service.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firebase_options.dart';
import 'screens/splash_screen.dart';
import 'services/home_widget_service.dart';
import 'services/noah_sync_service.dart';
import 'utils/app_theme.dart';
import 'widgets/focus_frame.dart';
import 'widgets/theme_transition.dart';

final ValueNotifier<String> themeNotifier = ValueNotifier<String>('light');

/// Index into [AppThemes.accents].
final ValueNotifier<int> accentNotifier = ValueNotifier<int>(AppThemes.ink);

final ValueNotifier<String> languageNotifier = ValueNotifier<String>('th');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  // Development only: `--dart-define=FIREBASE_EMULATOR_HOST=10.0.2.2` runs
  // the app against the local Firebase emulators instead of the real
  // project, so security tests never touch real users' data. Release
  // builds never set it.
  const emulatorHost = String.fromEnvironment('FIREBASE_EMULATOR_HOST');
  if (emulatorHost.isNotEmpty && !kReleaseMode) {
    // The offline cache file is named after the project, not the host, so
    // emulator data cached here would later be shown (and synced) by a
    // normal build on the same device. Keep emulator runs out of the cache.
    FirebaseFirestore.instance.settings =
        const Settings(persistenceEnabled: false);
    FirebaseFirestore.instance.useFirestoreEmulator(emulatorHost, 8080);
    await FirebaseAuth.instance.useAuthEmulator(emulatorHost, 9099);
  }
  // Proves requests come from the real app (measuring only until it is
  // enforced in the Firebase console). Not used against the emulators.
  if (emulatorHost.isEmpty) await AppCheckService.start();

  final prefs = await SharedPreferences.getInstance();

  final savedLang = prefs.getString('selected_language') ?? 'th';
  languageNotifier.value = savedLang == 'en' ? 'en' : 'th';
  // Dates and numbers follow the app language, not the device's.
  await initializeDateFormatting('th');
  await initializeDateFormatting('en');
  await HomeWidgetService.loadSettings();
  await NoahSyncService.loadSettings();
  Intl.defaultLocale = languageNotifier.value;

  final savedTheme = prefs.getString('app_theme_mode') ?? 'light';
  themeNotifier.value = savedTheme == 'dark' ? 'dark' : 'light';

  accentNotifier.value = (prefs.getInt('app_accent_index') ?? AppThemes.ink)
      .clamp(0, AppThemes.accents.length - 1);
  accentNotifier.addListener(() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setInt('app_accent_index', accentNotifier.value);
  });

  languageNotifier.addListener(() async {
    Intl.defaultLocale = languageNotifier.value;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      'selected_language',
      languageNotifier.value,
    );
  });

  themeNotifier.addListener(() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      'app_theme_mode',
      themeNotifier.value,
    );
  });

  runApp(const KeepTangApp());
}

class KeepTangApp extends StatelessWidget {
  const KeepTangApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: languageNotifier,
      builder: (context, currentLang, _) {
        return ValueListenableBuilder<String>(
          valueListenable: themeNotifier,
          builder: (context, currentThemeKey, _) {
            return ValueListenableBuilder<int>(
                valueListenable: accentNotifier,
                builder: (context, accent, _) => MaterialApp(
                      title: currentLang == 'th' ? 'เก็บตัง' : 'KeepTang',
                      debugShowCheckedModeBanner: false,
                      themeAnimationDuration: const Duration(milliseconds: 360),
                      themeAnimationCurve: Curves.easeInOutCubic,
                      locale: Locale(currentLang),
                      supportedLocales: const [
                        Locale('th'),
                        Locale('en'),
                      ],
                      localizationsDelegates: const [
                        GlobalMaterialLocalizations.delegate,
                        GlobalWidgetsLocalizations.delegate,
                        GlobalCupertinoLocalizations.delegate,
                      ],
                      builder: (context, child) => ThemeTransition.wrap(
                          FocusFrame(child: child ?? const SizedBox.shrink())),
                      theme: AppThemes.getTheme(currentThemeKey, accent),
                      home: const SplashScreen(),
                    ));
          },
        );
      },
    );
  }
}
