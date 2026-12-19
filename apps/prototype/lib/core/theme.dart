import 'package:material_ui/material_ui.dart';

/// Byahe365 color tokens, TRIAL: follows the new logo (Dec 18, 2026).
/// The logo teal #02C8AD is too light for white text (2.1:1), so buttons and text
/// use a deeper teal of the same hue. Orange is the warm counterpart at the same strength.
class BColors {
  static const teal = Color(0xFF02C8AD); // logo color: logo mark, highlights, gradient end
  static const green = Color(0xFF00806F); // primary: buttons, active nav, links (white text 4.8:1)
  static const greenDark = Color(0xFF005C50); // wordmark, footer, dark surfaces
  static const greenLight = Color(0xFF00A891); // icons, gradient end on buttons
  static const orange = Color(0xFFFF7A1A); // big CTA (Search / Book / Grab), pairs with the logo teal
  static const orangeDeep = Color(0xFFE85D04);
  static const orangeText = Color(0xFFC2410C); // small orange text such as prices (5.2:1)
  static const cream = Color(0xFFFFF0E3); // chips, promo cards (orange tint)
  static const mint = Color(0xFFE0F8F4); // soft teal tint
  static const ink = Color(0xFF061A20); // body text
  static const muted = Color(0xFF5B6B69); // secondary text
  static const bg = Color(0xFFFBFCFB);
  static const line = Color(0xFFE3E9E7);
  static const danger = Color(0xFFD92D20);
  static const ok = Color(0xFF12B76A);

  // Neutrals used by the React app (Tailwind slate). Kept so screens match 1:1.
  static const s900 = Color(0xFF0F172A);
  static const s700 = Color(0xFF334155);
  static const s600 = Color(0xFF475569);
  static const s500 = Color(0xFF64748B);
  static const s400 = Color(0xFF94A3B8);
  static const s300 = Color(0xFFCBD5E1);
  static const s200 = Color(0xFFE2E8F0);
  static const s100 = Color(0xFFF1F5F9);
  static const s50 = Color(0xFFF8FAFC);
  static const tile = Color(0xFFF2F8F7);
  static const tileLine = Color(0xFFE0EEEB);
  static const sidebarEnd = Color(0xFF003D35); // desktop sidebar gradient end
  static const red = Color(0xFFEF4444);
  static const blue = Color(0xFF2563EB);
  static const amber = Color(0xFFF59E0B);
  static const purple = Color(0xFF7C3AED);
  static const okBg = Color(0xFFDCFCE7);
  static const okText = Color(0xFF166534);

  /// Same as the React `linear-gradient(135deg, GREEN, #1a7a67)`.
  static const grad = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [green, greenLight]);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: BColors.green,
    primary: BColors.green,
    secondary: BColors.orange,
    surface: Colors.white,
    error: BColors.danger,
  );
  const font = 'PlusJakartaSans';
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: font,
    scaffoldBackgroundColor: BColors.bg,
    textTheme: const TextTheme(
      headlineMedium: TextStyle(fontWeight: FontWeight.w800, color: BColors.ink, height: 1.1),
      titleLarge: TextStyle(fontWeight: FontWeight.w700, color: BColors.ink),
      titleMedium: TextStyle(fontWeight: FontWeight.w700, color: BColors.ink),
      bodyMedium: TextStyle(color: BColors.ink),
      bodySmall: TextStyle(color: BColors.muted),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: BColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      centerTitle: false,
      titleTextStyle: TextStyle(fontFamily: font, fontWeight: FontWeight.w700, fontSize: 18, color: BColors.ink),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: BColors.green,
        foregroundColor: Colors.white,
        minimumSize: const Size(48, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontFamily: font, fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: BColors.green,
        minimumSize: const Size(48, 50),
        side: const BorderSide(color: BColors.line, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontFamily: font, fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: BColors.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: BColors.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: BColors.green, width: 2),
      ),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: BColors.line),
      ),
    ),
    chipTheme: const ChipThemeData(
      backgroundColor: BColors.cream,
      side: BorderSide.none,
      labelStyle: TextStyle(fontFamily: font, fontWeight: FontWeight.w600, color: BColors.greenDark),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: BColors.mint,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontFamily: font,
          fontSize: 12,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          color: s.contains(WidgetState.selected) ? BColors.green : BColors.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? BColors.green : BColors.muted)),
    ),
    dividerTheme: const DividerThemeData(color: BColors.line, space: 1),
  );
}

String peso(num v) {
  final whole = v.truncate().abs().toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
  final cents = v % 1 == 0 ? '' : '.${((v.abs() % 1) * 100).round().toString().padLeft(2, '0')}';
  return '${v < 0 ? '-' : ''}₱$whole$cents';
}
