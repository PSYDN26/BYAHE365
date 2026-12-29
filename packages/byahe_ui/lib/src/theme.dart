import 'package:byahe_ui/src/palette.dart';
import 'package:byahe_ui/src/tokens.dart';
import 'package:material_ui/material_ui.dart';

/// The one app theme. All three apps call this. Only the staff web passes
/// [BPalette.dark], for super admins who turn dark mode on.
ThemeData buildByaheTheme([BPalette c = BPalette.light]) {
  final scheme = ColorScheme.fromSeed(
    seedColor: BColors.green,
    brightness: c.isDark ? Brightness.dark : Brightness.light,
    primary: c.green,
    onPrimary: c.isDark ? c.bg : null,
    secondary: c.orange,
    surface: c.surface,
    error: c.danger,
  );
  TextStyle font(double? size, FontWeight weight, Color color) => TextStyle(
    fontFamily: kBrandFont,
    package: kUiPackage,
    fontSize: size,
    fontWeight: weight,
    color: color,
  );
  final controlShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(BRadius.control),
  );
  OutlineInputBorder inputBorder(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(BRadius.field),
        borderSide: BorderSide(color: color, width: width),
      );

  return ThemeData(
    useMaterial3: true,
    extensions: [c],
    colorScheme: scheme,
    fontFamily: kBrandFont,
    package: kUiPackage,
    scaffoldBackgroundColor: c.bg,
    // Plain ripple: lighter on low-end phones and web than the sparkle shader.
    splashFactory: InkRipple.splashFactory,
    textTheme: TextTheme(
      headlineMedium: font(null, FontWeight.w800, c.ink),
      titleLarge: font(null, FontWeight.w700, c.ink),
      titleMedium: font(null, FontWeight.w700, c.ink),
      bodyMedium: font(null, FontWeight.w400, c.ink),
      bodySmall: font(null, FontWeight.w400, c.muted),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: c.surface,
      foregroundColor: c.ink,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      centerTitle: false,
      // Same look as the prototype PageHead: white, bold, thin bottom line.
      shape: Border(bottom: BorderSide(color: c.s100)),
      titleTextStyle: font(17, FontWeight.w800, c.s900),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.fill,
        foregroundColor: Colors.white,
        minimumSize: const Size(kMinTouchTarget, 50),
        shape: controlShape,
        textStyle: font(15, FontWeight.w700, Colors.white),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.green,
        minimumSize: const Size(kMinTouchTarget, 50),
        side: BorderSide(color: c.line, width: 1.5),
        shape: controlShape,
        textStyle: font(14, FontWeight.w700, c.green),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      hintStyle: font(14, FontWeight.w500, c.s400),
      border: inputBorder(c.s200, 1.5),
      enabledBorder: inputBorder(c.s200, 1.5),
      focusedBorder: inputBorder(c.green, 1.5),
      errorBorder: inputBorder(c.danger, 1.5),
      focusedErrorBorder: inputBorder(c.danger, 1.5),
    ),
    cardTheme: CardThemeData(
      color: c.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(BRadius.card),
        side: BorderSide(color: c.line),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.isDark ? c.s100 : c.cream,
      side: BorderSide.none,
      labelStyle: font(null, FontWeight.w600, c.greenDark),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.surface,
      indicatorColor: c.mint,
      labelTextStyle: WidgetStateProperty.resolveWith((s) {
        final selected = s.contains(WidgetState.selected);
        return font(
          12,
          selected ? FontWeight.w700 : FontWeight.w500,
          selected ? c.green : c.muted,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          color: s.contains(WidgetState.selected) ? c.green : c.muted,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.green,
        textStyle: font(14, FontWeight.w700, c.green),
      ),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: c.s500,
      titleTextStyle: font(14, FontWeight.w700, c.s900),
      subtitleTextStyle: font(12, FontWeight.w500, c.s500),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(BRadius.control),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.fill : c.s300,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titleTextStyle: font(18, FontWeight.w800, c.s900),
      contentTextStyle: font(14, FontWeight.w500, c.s700),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(24),
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.snack,
      contentTextStyle: font(14, FontWeight.w600, Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dividerTheme: DividerThemeData(color: c.line, space: 1),
  );
}
