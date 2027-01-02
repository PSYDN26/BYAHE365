import 'package:material_ui/material_ui.dart';

/// Byahe365 color tokens (teal palette from the logo, decided Dec 18 2026).
///
/// Contrast: white text on [green] is 5.1:1. White on [orange] is only for
/// big bold button text; use [orangeText] for small orange text.
abstract final class BColors {
  static const logo = Color(0xFF02C8AD);
  static const green = Color(0xFF007D6C);
  static const greenDark = Color(0xFF005A50);
  static const greenLight = Color(0xFF02C8AD);
  static const orange = Color(0xFFFF7A1A);
  static const orangeDeep = Color(0xFFE8650A);
  static const orangeText = Color(0xFFC2410C);
  static const cream = Color(0xFFFFF2E8);
  static const mint = Color(0xFFE3FAF6);
  static const ink = Color(0xFF061A20);
  static const muted = Color(0xFF5B6B69);
  static const bg = Color(0xFFFBFCFB);
  static const line = Color(0xFFE3E9E7);
  static const danger = Color(0xFFD92D20);
  static const ok = Color(0xFF12B76A);
  static const okBg = Color(0xFFDCFCE7);
  static const okText = Color(0xFF166534);
  static const sidebarEnd = Color(0xFF003B34);

  // Slate neutrals, same as the React app (Tailwind).
  static const s900 = Color(0xFF0F172A);
  static const s700 = Color(0xFF334155);
  static const s600 = Color(0xFF475569);
  static const s500 = Color(0xFF64748B);
  static const s400 = Color(0xFF94A3B8);
  static const s300 = Color(0xFFCBD5E1);
  static const s200 = Color(0xFFE2E8F0);
  static const s100 = Color(0xFFF1F5F9);
  static const s50 = Color(0xFFF8FAFC);

  /// Brand gradient: primary to logo teal.
  static const grad = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [green, greenLight],
  );

  /// Teal to orange, only for the main button of the sign-in pages.
  static const gradBrand = LinearGradient(
    colors: [Color(0xFF00BD9C), Color(0xFFF97015)],
  );
}

/// Spacing scale (4-point grid).
abstract final class BSpace {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
}

/// Corner radii.
abstract final class BRadius {
  static const control = 14.0;
  static const field = 12.0;
  static const card = 18.0;
  static const pill = 999.0;
}

/// Minimum touch target (Android 48 dp, Apple 44 pt).
const double kMinTouchTarget = 48;

/// Font family and assets are served from this package.
const String kBrandFont = 'PlusJakartaSans';
const String kUiPackage = 'byahe_ui';
