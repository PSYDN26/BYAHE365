import 'package:material_ui/material_ui.dart';

/// Palette switch for comparing looks. Build with --dart-define=TEAL=true for
/// the "new logo teal" palette (Dec 18 proposal). Default = screenshot palette (Dec 16).
const tealPalette = bool.fromEnvironment('TEAL');

/// Byahe365 color tokens.
class BColors {
  static const logo = tealPalette
      ? Color(0xFF02C8AD)
      : Color(0xFF03564B); // logo fill
  static const green = tealPalette
      ? Color(0xFF007D6C)
      : Color(
          0xFF03564B,
        ); // primary buttons, headers, active nav (white text 5.1:1 in teal)
  static const greenDark = tealPalette
      ? Color(0xFF005A50)
      : Color(0xFF04473C); // wordmark, footer, dark surfaces
  static const greenLight = tealPalette
      ? Color(0xFF02C8AD)
      : Color(0xFF00786C); // gradient end, accents
  static const orange = tealPalette
      ? Color(0xFFFF7A1A)
      : Color(0xFFF57C00); // big CTA (Search / Book / Grab)
  static const orangeDeep = tealPalette ? Color(0xFFE8650A) : Color(0xFFE65100);
  static const orangeText = Color(
    0xFFC2410C,
  ); // small orange text such as prices
  static const cream = tealPalette
      ? Color(0xFFFFF2E8)
      : Color(0xFFFFF1DF); // chips, promo cards
  static const mint = tealPalette
      ? Color(0xFFE3FAF6)
      : Color(0xFFE8F6F2); // soft green tint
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
  static const tile = Color(0xFFF4F6F5);
  static const tileLine = Color(0xFFE7EBE9);
  static const sidebarEnd = tealPalette
      ? Color(0xFF003B34)
      : Color(0xFF022B25); // desktop sidebar gradient end
  static const red = Color(0xFFEF4444);
  static const blue = Color(0xFF2563EB);
  static const amber = Color(0xFFF59E0B);
  static const purple = Color(0xFF7C3AED);
  static const okBg = Color(0xFFDCFCE7);
  static const okText = Color(0xFF166534);

  /// Same as the React `linear-gradient(135deg, GREEN, #1a7a67)`.
  static const grad = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [green, greenLight],
  );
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
      headlineMedium: TextStyle(
        fontWeight: FontWeight.w800,
        color: BColors.ink,
        height: 1.1,
      ),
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
      titleTextStyle: TextStyle(
        fontFamily: font,
        fontWeight: FontWeight.w700,
        fontSize: 18,
        color: BColors.ink,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: BColors.green,
        foregroundColor: Colors.white,
        minimumSize: const Size(48, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(
          fontFamily: font,
          fontWeight: FontWeight.w700,
          fontSize: 15,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: BColors.green,
        minimumSize: const Size(48, 50),
        side: const BorderSide(color: BColors.line, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(
          fontFamily: font,
          fontWeight: FontWeight.w700,
          fontSize: 15,
        ),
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
      labelStyle: TextStyle(
        fontFamily: font,
        fontWeight: FontWeight.w600,
        color: BColors.greenDark,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: BColors.mint,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontFamily: font,
          fontSize: 12,
          fontWeight: s.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: s.contains(WidgetState.selected)
              ? BColors.green
              : BColors.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          color: s.contains(WidgetState.selected)
              ? BColors.green
              : BColors.muted,
        ),
      ),
    ),
    dividerTheme: const DividerThemeData(color: BColors.line, space: 1),
  );
}

String peso(num v) {
  final whole = v.truncate().abs().toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]},',
  );
  final cents = v % 1 == 0
      ? ''
      : '.${((v.abs() % 1) * 100).round().toString().padLeft(2, '0')}';
  return '${v < 0 ? '-' : ''}₱$whole$cents';
}
