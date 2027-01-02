import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_tokens.dart';
import 'box_input_border.dart';
import 'readable.dart';

class AppThemes {
  /// Accent colours offered in settings, by the number that is saved for
  /// them. [ink] is no hue at all: the colour of writing, so the only colours
  /// on a page are the user's own accounts and categories.
  static const accents = <Color>[
    Color(0xFF007AFF),
    Color(0xFF0A665E),
    Color(0xFF2E9B4F),
    Color(0xFFFF8A00),
    Color(0xFFE91E63),
    Color(0xFF7C4DFF),
    Color(0xFFD32F2F),
    Color(0xFF00A7C4),
    _ink,
  ];

  /// What the app wears until the user picks something.
  static const ink = 8;

  /// The order they are offered in.
  static const accentOrder = <int>[ink, 0, 1, 2, 3, 4, 5, 6, 7];

  /// An accent as a dot to pick it by. Ink is the page's own ink: black on
  /// white, white on black.
  static Color swatch(int accent, Brightness page) =>
      accent == ink && page == Brightness.dark
          ? _paper
          : accents[accent.clamp(0, accents.length - 1)];

  static const _ink = Color(0xFF17191C);
  static const _paper = Color(0xFFF2F3F4);

  static ThemeData lightTheme([int accent = ink]) {
    final primary = _fill(accents[accent.clamp(0, accents.length - 1)]);
    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.light,
      dynamicSchemeVariant: accent == ink
          ? DynamicSchemeVariant.monochrome
          : DynamicSchemeVariant.tonalSpot,
    ).copyWith(
      primary: primary,
      onPrimary: Readable.inkOn(primary),
      secondary: primary,
      onSecondary: Readable.inkOn(primary),
      surface: Colors.white,
      onSurface: _ink,
      onSurfaceVariant: const Color(0xFF565C64),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: const Color(0xFFF7F8F9),
      surfaceContainer: const Color(0xFFF1F2F4),
      surfaceContainerHigh: const Color(0xFFEAECEF),
      surfaceContainerHighest: const Color(0xFFE3E5E9),
      outline: const Color(0xFF7C838C),
      outlineVariant: const Color(0xFFDADDE2),
    );

    return _build(
      scheme: scheme,
      scaffold: const Color(0xFFF1F2F4),
      card: Colors.white,
      border: const Color(0xFFDFE2E6),
      inputFill: const Color(0xFFEDEFF1),
      dialog: Colors.white,
    );
  }

  static ThemeData darkTheme([int accent = ink]) {
    final base = accents[accent.clamp(0, accents.length - 1)];
    // Dark surfaces need a lighter accent to keep the same contrast.
    final primary = accent == ink
        ? _paper
        : accent == 0
            ? const Color(0xFF3D9BFF)
            : _lighten(base, .08);
    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.dark,
      dynamicSchemeVariant: accent == ink
          ? DynamicSchemeVariant.monochrome
          : DynamicSchemeVariant.tonalSpot,
    ).copyWith(
      primary: primary,
      onPrimary: Readable.inkOn(primary),
      secondary: primary,
      onSecondary: Readable.inkOn(primary),
      surface: const Color(0xFF1D1F22),
      onSurface: _paper,
      onSurfaceVariant: const Color(0xFFABB1B9),
      surfaceContainerLowest: const Color(0xFF121314),
      surfaceContainerLow: const Color(0xFF181A1C),
      surfaceContainer: const Color(0xFF1D1F22),
      surfaceContainerHigh: const Color(0xFF26292D),
      surfaceContainerHighest: const Color(0xFF30343A),
      outline: const Color(0xFF858C95),
      outlineVariant: const Color(0xFF383C43),
    );

    return _build(
      scheme: scheme,
      scaffold: const Color(0xFF121314),
      card: const Color(0xFF1D1F22),
      border: const Color(0xFF2E3237),
      inputFill: const Color(0xFF282B2F),
      dialog: const Color(0xFF1D1F22),
    );
  }

  /// The accent as a button's colour: a little darker where that is enough
  /// for white text; the bright ones (orange, cyan) keep their colour and
  /// take dark text instead.
  static Color _fill(Color accent) =>
      Readable.contrast(accent, Colors.white) >= 3.5
          ? Readable.underWhite(accent)
          : accent;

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

  static ThemeData getTheme(String themeKey, [int accent = ink]) {
    return themeKey == 'dark' ? darkTheme(accent) : lightTheme(accent);
  }

  static ThemeData _build({
    required ColorScheme scheme,
    required Color scaffold,
    required Color card,
    required Color border,
    required Color inputFill,
    required Color dialog,
  }) {
    final baseTextTheme = ThemeData(
      brightness: scheme.brightness,
      fontFamily: AppTypography.text,
      useMaterial3: true,
    ).textTheme;
    const buttonText = TextStyle(
      fontFamily: AppTypography.text,
      fontSize: 16,
      fontWeight: FontWeight.w600,
      height: 1.35,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: scheme.brightness,
      fontFamily: AppTypography.text,
      splashFactory: InkRipple.splashFactory,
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

      // The app brings its own fonts, so Thai sits the same on every phone;
      // whatever they lack (emoji, other scripts) still comes from the system.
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
        centerTitle: false,
        titleSpacing: 4,
        titleTextStyle: AppTypography.title(scheme.onSurface),
      ),

      // A card is a lighter piece of the page. Nothing around it: no edge,
      // no shadow.
      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: AppRadius.circularLg,
        ),
      ),

      chipTheme: ChipThemeData(
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.circularSm),
        side: BorderSide.none,
        backgroundColor: inputFill,
        // A labelStyle here replaces Material's default one, colour included;
        // without a colour the labels came out white on light chips.
        labelStyle: TextStyle(
          fontFamily: AppTypography.text,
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
            states.contains(WidgetState.selected) ? scheme.onPrimary : null),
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
          textStyle: buttonText,
        ),
      ),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: AppSizes.minButtonSize,
          shape: const RoundedRectangleBorder(
            borderRadius: AppRadius.circularMd,
          ),
          textStyle: buttonText,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: AppSizes.minButtonSize,
          side: BorderSide(color: border),
          shape: const RoundedRectangleBorder(
            borderRadius: AppRadius.circularMd,
          ),
          textStyle: buttonText,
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
        border: const BoxInputBorder(radius: AppRadius.md),
        enabledBorder: const BoxInputBorder(radius: AppRadius.md),
        disabledBorder: const BoxInputBorder(radius: AppRadius.md),
        focusedBorder: BoxInputBorder(
          radius: AppRadius.md,
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
        errorBorder: BoxInputBorder(
          radius: AppRadius.md,
          borderSide: BorderSide(color: scheme.error, width: 1.5),
        ),
        focusedErrorBorder: BoxInputBorder(
          radius: AppRadius.md,
          borderSide: BorderSide(color: scheme.error, width: 2),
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
          fontFamily: AppTypography.text,
          color: scheme.onInverseSurface,
          fontSize: 15,
          height: 1.4,
        ),
        actionTextColor: scheme.inversePrimary,
        shape: const RoundedRectangleBorder(
          borderRadius: AppRadius.circularSm,
        ),
      ),

      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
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
