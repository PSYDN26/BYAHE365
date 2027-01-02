import 'package:byahe_ui/src/tokens.dart';
import 'package:material_ui/material_ui.dart';

/// Colours that follow the theme: read them with `context.colors`.
///
/// [light] is exactly [BColors], so screens look the same as before in the
/// light theme. [dark] is for the Super Admin web (B365-061). Neutrals keep
/// their role, not their shade: `s900` is always the strongest text and `s50`
/// always the faintest fill.
///
/// Use [BColors] only where the background never changes (photos, map tiles,
/// brand gradients).
@immutable
class BPalette extends ThemeExtension<BPalette> {
  const BPalette({
    required this.isDark,
    required this.surface,
    required this.fill,
    required this.green,
    required this.greenDark,
    required this.orange,
    required this.orangeText,
    required this.cream,
    required this.mint,
    required this.ink,
    required this.muted,
    required this.bg,
    required this.line,
    required this.danger,
    required this.okBg,
    required this.okText,
    required this.dangerText,
    required this.dangerBg,
    required this.dangerSoft,
    required this.dangerLine,
    required this.okSoft,
    required this.okLine,
    required this.warmBg,
    required this.warmSoft,
    required this.warmLine,
    required this.warmText,
    required this.snack,
    required this.s900,
    required this.s700,
    required this.s600,
    required this.s500,
    required this.s400,
    required this.s300,
    required this.s200,
    required this.s100,
    required this.s50,
  });

  static const light = BPalette(
    isDark: false,
    surface: Colors.white,
    fill: BColors.green,
    green: BColors.green,
    greenDark: BColors.greenDark,
    orange: BColors.orange,
    orangeText: BColors.orangeText,
    cream: BColors.cream,
    mint: BColors.mint,
    ink: BColors.ink,
    muted: BColors.muted,
    bg: BColors.bg,
    line: BColors.line,
    danger: BColors.danger,
    okBg: BColors.okBg,
    okText: BColors.okText,
    dangerText: Color(0xFFDC2626),
    dangerBg: Color(0xFFFEE4E2),
    dangerSoft: Color(0xFFFEF2F2),
    dangerLine: Color(0xFFFECACA),
    okSoft: Color(0xFFF0FDF4),
    okLine: Color(0xFFBBF7D0),
    warmBg: Color(0xFFFFEDD5),
    warmSoft: Color(0xFFFFF7ED),
    warmLine: Color(0xFFFED7AA),
    warmText: Color(0xFF9A3412),
    snack: BColors.s900,
    s900: BColors.s900,
    s700: BColors.s700,
    s600: BColors.s600,
    s500: BColors.s500,
    s400: BColors.s400,
    s300: BColors.s300,
    s200: BColors.s200,
    s100: BColors.s100,
    s50: BColors.s50,
  );

  static const dark = BPalette(
    isDark: true,
    surface: Color(0xFF122023),
    fill: Color(0xFF007D6C),
    green: Color(0xFF2FD0B8),
    greenDark: Color(0xFF8AEBDC),
    orange: Color(0xFFFF8A35),
    orangeText: Color(0xFFFFA366),
    cream: Color(0xFF38261A),
    mint: Color(0xFF103A35),
    ink: Color(0xFFEAF2F1),
    muted: Color(0xFF9FB2B1),
    bg: Color(0xFF0A1517),
    line: Color(0xFF2A4046),
    danger: Color(0xFFFF8A80),
    okBg: Color(0xFF12371F),
    okText: Color(0xFF7BE0A0),
    dangerText: Color(0xFFFF8A80),
    dangerBg: Color(0xFF45201F),
    dangerSoft: Color(0xFF331B1C),
    dangerLine: Color(0xFF6E3230),
    okSoft: Color(0xFF10291A),
    okLine: Color(0xFF24583A),
    warmBg: Color(0xFF43301D),
    warmSoft: Color(0xFF2B2119),
    warmLine: Color(0xFF6B4526),
    warmText: Color(0xFFFFB98A),
    snack: Color(0xFF2A4046),
    s900: Color(0xFFF0F6F6),
    s700: Color(0xFFCFDBDD),
    s600: Color(0xFFB3C4C7),
    s500: Color(0xFF9CB1B5),
    s400: Color(0xFF869DA2),
    s300: Color(0xFF45616A),
    s200: Color(0xFF2A4046),
    s100: Color(0xFF1F3237),
    s50: Color(0xFF17282C),
  );

  final bool isDark;

  /// Cards, menus, fields and dialogs.
  final Color surface;

  /// Teal behind white text or a white icon. Same in both modes.
  final Color fill;

  /// Teal text, icons and lines on [surface].
  final Color green;

  final Color greenDark;
  final Color orange;
  final Color orangeText;
  final Color cream;
  final Color mint;
  final Color ink;
  final Color muted;
  final Color bg;
  final Color line;
  final Color danger;
  final Color okBg;
  final Color okText;

  /// Text on [dangerSoft].
  final Color dangerText;

  final Color dangerBg;
  final Color dangerSoft;
  final Color dangerLine;
  final Color okSoft;
  final Color okLine;
  final Color warmBg;
  final Color warmSoft;
  final Color warmLine;
  final Color warmText;

  /// Snack bar behind white text.
  final Color snack;

  final Color s900;
  final Color s700;
  final Color s600;
  final Color s500;
  final Color s400;
  final Color s300;
  final Color s200;
  final Color s100;
  final Color s50;

  // The app switches between the two fixed palettes; nothing edits one colour.
  @override
  BPalette copyWith() => this;

  @override
  BPalette lerp(BPalette? other, double t) {
    if (other == null || identical(this, other)) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return BPalette(
      isDark: t < 0.5 ? isDark : other.isDark,
      surface: mix(surface, other.surface),
      fill: mix(fill, other.fill),
      green: mix(green, other.green),
      greenDark: mix(greenDark, other.greenDark),
      orange: mix(orange, other.orange),
      orangeText: mix(orangeText, other.orangeText),
      cream: mix(cream, other.cream),
      mint: mix(mint, other.mint),
      ink: mix(ink, other.ink),
      muted: mix(muted, other.muted),
      bg: mix(bg, other.bg),
      line: mix(line, other.line),
      danger: mix(danger, other.danger),
      okBg: mix(okBg, other.okBg),
      okText: mix(okText, other.okText),
      dangerText: mix(dangerText, other.dangerText),
      dangerBg: mix(dangerBg, other.dangerBg),
      dangerSoft: mix(dangerSoft, other.dangerSoft),
      dangerLine: mix(dangerLine, other.dangerLine),
      okSoft: mix(okSoft, other.okSoft),
      okLine: mix(okLine, other.okLine),
      warmBg: mix(warmBg, other.warmBg),
      warmSoft: mix(warmSoft, other.warmSoft),
      warmLine: mix(warmLine, other.warmLine),
      warmText: mix(warmText, other.warmText),
      snack: mix(snack, other.snack),
      s900: mix(s900, other.s900),
      s700: mix(s700, other.s700),
      s600: mix(s600, other.s600),
      s500: mix(s500, other.s500),
      s400: mix(s400, other.s400),
      s300: mix(s300, other.s300),
      s200: mix(s200, other.s200),
      s100: mix(s100, other.s100),
      s50: mix(s50, other.s50),
    );
  }
}

/// Theme colours and text style of the nearest theme.
extension BThemeContext on BuildContext {
  BPalette get colors => Theme.of(this).extension<BPalette>() ?? BPalette.light;

  /// [bText] whose default colour follows the theme.
  TextStyle bText(
    double size, {
    FontWeight weight = FontWeight.w500,
    Color? color,
    double? height,
    double? letterSpacing,
  }) => TextStyle(
    fontFamily: kBrandFont,
    package: kUiPackage,
    fontSize: size,
    fontWeight: weight,
    color: color ?? colors.s900,
    height: height,
    letterSpacing: letterSpacing,
  );
}
