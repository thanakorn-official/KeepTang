import 'package:flutter/material.dart';

class AppThemes {
  /// Accent colours offered in settings. Index 0 is the original blue.
  static const accents = <Color>[
    Color(0xFF007AFF),
    Color(0xFF0A665E),
    Color(0xFF2E9B4F),
    Color(0xFFFF8A00),
    Color(0xFFE91E63),
    Color(0xFF7C4DFF),
    Color(0xFFD32F2F),
    Color(0xFF00A7C4),
  ];

  static ThemeData lightTheme([int accent = 0]) {
    final primary = accents[accent.clamp(0, accents.length - 1)];
    final secondary =
        accent == 0 ? const Color(0xFF5856D6) : _shiftHue(primary, 40);

    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.light,
    ).copyWith(
      primary: primary,
      onPrimary: Colors.white,
      secondary: secondary,
      surface: Colors.white,
    );

    return _build(
      scheme: scheme,
      scaffold: const Color(0xFFF4F6FB),
      card: Colors.white,
      border: const Color(0xFFE4E8F1),
      inputFill: const Color(0xFFEEF1F8),
      dialog: Colors.white,
      fabBg: primary,
      fabFg: Colors.white,
    );
  }

  static ThemeData darkTheme([int accent = 0]) {
    final base = accents[accent.clamp(0, accents.length - 1)];
    // Dark surfaces need a lighter accent to keep the same contrast.
    final primary = accent == 0 ? const Color(0xFF0A84FF) : _lighten(base, .08);
    final secondary =
        accent == 0 ? const Color(0xFF5E5CE6) : _shiftHue(primary, 40);

    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.dark,
    ).copyWith(
      primary: primary,
      onPrimary: Colors.white,
      secondary: secondary,
      surface: const Color(0xFF171A20),
      surfaceContainerLowest: const Color(0xFF0E1013),
      surfaceContainerLow: const Color(0xFF13161B),
      surfaceContainer: const Color(0xFF171A20),
      surfaceContainerHigh: const Color(0xFF1D2128),
      surfaceContainerHighest: const Color(0xFF252A33),
      outlineVariant: const Color(0xFF2A2F38),
    );

    return _build(
      scheme: scheme,
      scaffold: const Color(0xFF0E1013),
      card: const Color(0xFF171A20),
      border: const Color(0xFF282D36),
      inputFill: const Color(0xFF13161B),
      dialog: const Color(0xFF1D2128),
      fabBg: primary,
      fabFg: Colors.white,
    );
  }

  static Color _shiftHue(Color c, double degrees) {
    final hsl = HSLColor.fromColor(c);
    return hsl.withHue((hsl.hue + degrees) % 360).toColor();
  }

  static Color _lighten(Color c, double amount) {
    final hsl = HSLColor.fromColor(c);
    return hsl
        .withLightness((hsl.lightness + amount).clamp(0.0, 1.0))
        .toColor();
  }

  static ThemeData getTheme(String themeKey, [int accent = 0]) {
    return themeKey == 'dark' ? darkTheme(accent) : lightTheme(accent);
  }

  static ThemeData _build({
    required ColorScheme scheme,
    required Color scaffold,
    required Color card,
    required Color border,
    required Color inputFill,
    required Color dialog,
    required Color fabBg,
    required Color fabFg,
  }) {
    final baseTextTheme = ThemeData(
      brightness: scheme.brightness,
      useMaterial3: true,
    ).textTheme;

    return ThemeData(
      useMaterial3: true,
      brightness: scheme.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffold,

      // ใช้ฟอนต์ระบบที่ Flutter เลือกให้
      // เพื่อรองรับ fallback ของภาษาไทยบนแต่ละแพลตฟอร์ม
      textTheme: baseTextTheme.apply(
        bodyColor: scheme.onSurface,
        displayColor: scheme.onSurface,
      ),

      appBarTheme: AppBarTheme(
        // Transparent, so the page background runs up behind the bar.
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          color: scheme.onSurface,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),

      cardTheme: CardThemeData(
        color: card,
        // Light cards float on a soft blue-grey shadow; dark cards are
        // separated by their hairline border instead.
        elevation: scheme.brightness == Brightness.light ? 2 : 0,
        shadowColor: const Color(0x1F2A3A6B),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: border.withValues(alpha: .7), width: 0.8),
        ),
      ),

      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        side: BorderSide(color: border),
        // A labelStyle here replaces Material's default one, colour included;
        // without a colour the labels came out white on light chips.
        labelStyle: TextStyle(
          fontWeight: FontWeight.w600,
          color: WidgetStateColor.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return scheme.onSurface.withValues(alpha: .38);
            }
            return states.contains(WidgetState.selected)
                ? scheme.onSecondaryContainer
                : scheme.onSurfaceVariant;
          }),
        ),
      ),

      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? Colors.white : null),
        trackColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? scheme.primary : null),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          side: BorderSide(color: border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),

      listTileTheme: ListTileThemeData(
        iconColor: scheme.primary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),

      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: inputFill,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: border.withValues(alpha: .8)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: scheme.primary,
            width: 1.6,
          ),
        ),
      ),

      dialogTheme: DialogThemeData(
        backgroundColor: dialog,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        titleTextStyle: TextStyle(
          color: scheme.onSurface,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),

      // Every modal bottom sheet shares one look: soft rounded top, a
      // visible drag handle, a dimmed backdrop and a comfortable max width
      // on tablets and desktop.
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: dialog,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: dialog,
        modalBarrierColor: Colors.black.withValues(alpha: 0.42),
        elevation: 0,
        modalElevation: 0,
        showDragHandle: true,
        dragHandleColor: scheme.outlineVariant,
        dragHandleSize: const Size(44, 5),
        clipBehavior: Clip.antiAlias,
        constraints: const BoxConstraints(maxWidth: 640),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),

      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(
          color: scheme.onInverseSurface,
          fontSize: 14,
        ),
        actionTextColor: scheme.inversePrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),

      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: fabBg,
        foregroundColor: fabFg,
        elevation: 4,
        highlightElevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),

      dividerTheme: DividerThemeData(
        color: border,
        thickness: 1,
        space: 1,
      ),

      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
      ),
    );
  }
}
