import 'package:flutter/material.dart';

/// ระยะห่างมาตรฐานของแอป KeepTang (หน่วยเป็น dp)
abstract final class AppSpacing {
  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 24.0;
  static const double xxl = 32.0;

  static const EdgeInsets pagePadding = EdgeInsets.symmetric(
    horizontal: lg,
    vertical: md,
  );
  static const EdgeInsets cardPadding = EdgeInsets.all(lg);
  static const EdgeInsets inputPadding = EdgeInsets.symmetric(
    horizontal: lg,
    vertical: 14.0,
  );
}

/// รัศมีความโค้งมาตรฐานของมุมการ์ด ปุ่ม ชิป และ sheet
abstract final class AppRadius {
  static const double sm = 12.0;
  static const double md = 16.0;
  static const double fab = 20.0;
  static const double lg = 22.0;
  static const double dialog = 24.0;
  static const double xl = 28.0;

  static const BorderRadius circularSm = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius circularMd = BorderRadius.all(Radius.circular(md));
  static const BorderRadius circularFab =
      BorderRadius.all(Radius.circular(fab));
  static const BorderRadius circularLg = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius circularDialog =
      BorderRadius.all(Radius.circular(dialog));
  static const BorderRadius circularXl = BorderRadius.all(Radius.circular(xl));

  static const BorderRadius sheetTop = BorderRadius.vertical(
    top: Radius.circular(xl),
  );
}

/// ค่าความสูง (elevation) และความหนาเส้นขอบตามโหมดสว่าง/มืด
abstract final class AppElevation {
  static const double none = 0.0;
  static const double cardLight = 2.0;
  static const double cardDark = 0.0;
  static const double fab = 4.0;
  static const double fabHighlight = 6.0;
  static const double hairlineWidth = 0.8;
  static const double focusedBorderWidth = 1.6;

  static double card(Brightness brightness) =>
      brightness == Brightness.light ? cardLight : cardDark;
}

/// เงามาตรฐาน: โหมดสว่างใช้เงานุ่ม โหมดมืดใช้เส้นขอบ hairline แทนเงา
abstract final class AppShadows {
  static const Color cardShadowColor = Color(0x1F2A3A6B);

  static const List<BoxShadow> soft = <BoxShadow>[
    BoxShadow(
      color: Color(0x142A3A6B),
      blurRadius: 16.0,
      offset: Offset(0, 6),
    ),
  ];

  static List<BoxShadow> card(Brightness brightness) =>
      brightness == Brightness.light ? soft : const <BoxShadow>[];
}

/// ขนาดพื้นที่แตะและองค์ประกอบมาตรฐานเพื่อการกดที่สะดวก
abstract final class AppSizes {
  static const double minTap = 48.0;
  static const Size minTapSize = Size(minTap, minTap);
  static const Size minButtonSize = Size(64.0, minTap);
  static const Size dragHandleSize = Size(44.0, 5.0);
  static const double sheetMaxWidth = 640.0;
}

/// ตัวช่วยปรับปรุงสัดส่วนข้อความโดยไม่บังคับ fontFamily
/// เพื่อคงระบบ fallback ภาษาไทยและป้องกันสระ/วรรณยุกต์ถูกตัด
abstract final class AppTypography {
  static TextTheme applyThaiMetrics(
    TextTheme base, {
    required Color color,
  }) {
    TextStyle? withMetrics(TextStyle? style, double height) =>
        style?.copyWith(height: height, color: color);

    return base.copyWith(
      displayLarge: withMetrics(base.displayLarge, 1.30),
      displayMedium: withMetrics(base.displayMedium, 1.30),
      displaySmall: withMetrics(base.displaySmall, 1.32),
      headlineLarge: withMetrics(base.headlineLarge, 1.32),
      headlineMedium: withMetrics(base.headlineMedium, 1.35),
      headlineSmall: withMetrics(base.headlineSmall, 1.35),
      titleLarge: withMetrics(base.titleLarge, 1.38),
      titleMedium: withMetrics(base.titleMedium, 1.38),
      titleSmall: withMetrics(base.titleSmall, 1.38),
      bodyLarge: withMetrics(base.bodyLarge, 1.45),
      bodyMedium: withMetrics(base.bodyMedium, 1.42),
      bodySmall: withMetrics(base.bodySmall, 1.40),
      labelLarge: withMetrics(base.labelLarge, 1.35),
      labelMedium: withMetrics(base.labelMedium, 1.35),
      labelSmall: withMetrics(base.labelSmall, 1.35),
    );
  }

  static TextStyle title(Color color, {double fontSize = 18.0}) => TextStyle(
        color: color,
        fontSize: fontSize,
        fontWeight: FontWeight.w700,
        height: 1.38,
      );
}

/// ค่ามาตรฐานของระยะเวลาและ curve สำหรับแอนิเมชันทั้งแอป
abstract final class AppMotion {
  static const Duration short = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 250);
  static const Duration long = Duration(milliseconds: 400);
  static const Duration stagger = Duration(milliseconds: 40);

  static const Curve standard = Curves.easeOutCubic;
  static const Curve emphasized = Curves.easeInOutCubicEmphasized;
  static const Curve decelerate = Curves.easeOutQuart;

  /// คืนค่า true เมื่อผู้ใช้เปิดโหมดลดการเคลื่อนไหว (Reduce Motion)
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// คืนค่า [Duration.zero] ทันทีเมื่อผู้ใช้เปิด Reduce Motion
  static Duration duration(BuildContext context, Duration d) =>
      reduced(context) ? Duration.zero : d;

  /// คำนวณ delay แบบไล่ลำดับสำหรับ list/card และคืน [Duration.zero] เมื่อลดการเคลื่อนไหว
  static Duration staggerDelay(
    BuildContext context,
    int index, {
    int maxIndex = 8,
  }) =>
      reduced(context) ? Duration.zero : stagger * index.clamp(0, maxIndex);
}
