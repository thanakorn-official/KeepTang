import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_tokens.dart';
import 'readable.dart';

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
    final primary = _fill(accents[accent.clamp(0, accents.length - 1)]);
    final secondary =
        accent == 0 ? const Color(0xFF5856D6) : _shiftHue(primary, 40);

    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.light,
    ).copyWith(
      primary: primary,
      onPrimary: Readable.inkOn(primary),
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
      fabFg: Readable.inkOn(primary),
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
      onPrimary: Readable.inkOn(primary),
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
      fabFg: Readable.inkOn(primary),
    );
  }

  /// The accent as a button's colour: a little darker where that is enough
  /// for white text; the bright ones (orange, cyan) keep their colour and
  /// take dark text instead.
  static Color _fill(Color accent) =>
      Readable.contrast(accent, Colors.white) >= 3.5
          ? Readable.underWhite(accent)
          : accent;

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

  /// The phone's clock and battery, over a page of [page]'s brightness.
  static SystemUiOverlayStyle statusBar(Brightness page) =>
      (page == Brightness.light
              ? SystemUiOverlayStyle.dark
              : SystemUiOverlayStyle.light)
          .copyWith(statusBarColor: Colors.transparent);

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

      // Each system's own page change, in the kind that keeps the old page
      // until the new one covers it. Android's default now fades the two at
      // once over plain white, which reads as a flash on every press of Back.
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android:
              PredictiveBackFullscreenPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: ZoomPageTransitionsBuilder(),
          TargetPlatform.linux: ZoomPageTransitionsBuilder(),
        },
      ),

      // ใช้ฟอนต์ระบบที่ Flutter เลือกให้
      // เพื่อรองรับ fallback ของภาษาไทยบนแต่ละแพลตฟอร์ม
      textTheme: AppTypography.applyThaiMetrics(
        baseTextTheme,
        color: scheme.onSurface,
      ),

      appBarTheme: AppBarTheme(
        // Transparent, so the page background runs up behind the bar.
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        // Said here because Flutter guesses it from the bar's own colour, and
        // a clear bar counts as black: white icons on a white page.
        systemOverlayStyle: statusBar(scheme.brightness),
        elevation: AppElevation.none,
        scrolledUnderElevation: AppElevation.none,
        centerTitle: true,
        titleTextStyle: AppTypography.title(scheme.onSurface),
      ),

      cardTheme: CardThemeData(
        color: card,
        // Light cards float on a soft blue-grey shadow; dark cards are
        // separated by their hairline border instead.
        elevation: AppElevation.card(scheme.brightness),
        shadowColor: AppShadows.cardShadowColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.circularLg,
          side: BorderSide(
            color: border.withValues(alpha: .7),
            width: AppElevation.hairlineWidth,
          ),
        ),
      ),

      chipTheme: ChipThemeData(
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.circularSm),
        side: BorderSide(color: border),
        // A labelStyle here replaces Material's default one, colour included;
        // without a colour the labels came out white on light chips.
        labelStyle: TextStyle(
          fontWeight: FontWeight.w600,
          height: 1.35,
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

      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: AppSizes.minTapSize,
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: AppSizes.minTapSize,
          shape: const RoundedRectangleBorder(
            borderRadius: AppRadius.circularSm,
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, height: 1.35),
        ),
      ),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: AppSizes.minButtonSize,
          shape: const RoundedRectangleBorder(
            borderRadius: AppRadius.circularMd,
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, height: 1.35),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: AppSizes.minButtonSize,
          side: BorderSide(color: border),
          shape: const RoundedRectangleBorder(
            borderRadius: AppRadius.circularMd,
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, height: 1.35),
        ),
      ),

      listTileTheme: ListTileThemeData(
        iconColor: scheme.primary,
        minVerticalPadding: AppSpacing.md,
        shape: const RoundedRectangleBorder(
          borderRadius: AppRadius.circularSm,
        ),
      ),

      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: inputFill,
        contentPadding: AppSpacing.inputPadding,
        border: const OutlineInputBorder(
          borderRadius: AppRadius.circularMd,
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.circularMd,
          borderSide: BorderSide(color: border.withValues(alpha: .8)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.circularMd,
          borderSide: BorderSide(
            color: scheme.primary,
            width: AppElevation.focusedBorderWidth,
          ),
        ),
      ),

      dialogTheme: DialogThemeData(
        backgroundColor: dialog,
        shape: const RoundedRectangleBorder(
          borderRadius: AppRadius.circularDialog,
        ),
        titleTextStyle: AppTypography.title(scheme.onSurface),
      ),

      // Every modal bottom sheet shares one look: soft rounded top, a
      // visible drag handle, a dimmed backdrop and a comfortable max width
      // on tablets and desktop.
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: dialog,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: dialog,
        modalBarrierColor: Colors.black.withValues(alpha: 0.42),
        elevation: AppElevation.none,
        modalElevation: AppElevation.none,
        showDragHandle: true,
        dragHandleColor: scheme.outlineVariant,
        dragHandleSize: AppSizes.dragHandleSize,
        clipBehavior: Clip.antiAlias,
        constraints: const BoxConstraints(maxWidth: AppSizes.sheetMaxWidth),
        shape: const RoundedRectangleBorder(
          borderRadius: AppRadius.sheetTop,
        ),
      ),

      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(
          color: scheme.onInverseSurface,
          fontSize: 14,
          height: 1.4,
        ),
        actionTextColor: scheme.inversePrimary,
        shape: const RoundedRectangleBorder(
          borderRadius: AppRadius.circularSm,
        ),
      ),

      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: fabBg,
        foregroundColor: fabFg,
        elevation: AppElevation.fab,
        highlightElevation: AppElevation.fabHighlight,
        shape: const RoundedRectangleBorder(
          borderRadius: AppRadius.circularFab,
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
