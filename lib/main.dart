import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firebase_options.dart';
import 'screens/splash_screen.dart';
import 'utils/app_theme.dart';
import 'widgets/theme_transition.dart';

final ValueNotifier<String> themeNotifier = ValueNotifier<String>('light');

/// Index into [AppThemes.accents].
final ValueNotifier<int> accentNotifier = ValueNotifier<int>(0);

final ValueNotifier<String> languageNotifier = ValueNotifier<String>('th');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  final prefs = await SharedPreferences.getInstance();

  final savedLang = prefs.getString('selected_language') ?? 'th';
  languageNotifier.value = savedLang == 'en' ? 'en' : 'th';
  // Dates and numbers follow the app language, not the device's.
  await initializeDateFormatting('th');
  await initializeDateFormatting('en');
  Intl.defaultLocale = languageNotifier.value;

  final savedTheme = prefs.getString('app_theme_mode') ?? 'light';
  themeNotifier.value = savedTheme == 'dark' ? 'dark' : 'light';

  accentNotifier.value = (prefs.getInt('app_accent_index') ?? 0)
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
                      builder: (context, child) => ThemeTransition.wrap(child),
                      theme: AppThemes.getTheme(currentThemeKey, accent),
                      home: const SplashScreen(),
                    ));
          },
        );
      },
    );
  }
}
