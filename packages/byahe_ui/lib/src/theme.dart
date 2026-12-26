import 'package:byahe_ui/src/tokens.dart';
import 'package:material_ui/material_ui.dart';

/// The one app theme. All three apps call this.
ThemeData buildByaheTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: BColors.green,
    primary: BColors.green,
    secondary: BColors.orange,
    surface: Colors.white,
    error: BColors.danger,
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
    colorScheme: scheme,
    fontFamily: kBrandFont,
    package: kUiPackage,
    scaffoldBackgroundColor: BColors.bg,
    // Plain ripple: lighter on low-end phones and web than the sparkle shader.
    splashFactory: InkRipple.splashFactory,
    textTheme: TextTheme(
      headlineMedium: font(null, FontWeight.w800, BColors.ink),
      titleLarge: font(null, FontWeight.w700, BColors.ink),
      titleMedium: font(null, FontWeight.w700, BColors.ink),
      bodyMedium: font(null, FontWeight.w400, BColors.ink),
      bodySmall: font(null, FontWeight.w400, BColors.muted),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: BColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      centerTitle: false,
      // Same look as the prototype PageHead: white, bold, thin bottom line.
      shape: const Border(bottom: BorderSide(color: BColors.s100)),
      titleTextStyle: font(17, FontWeight.w800, BColors.s900),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: BColors.green,
        foregroundColor: Colors.white,
        minimumSize: const Size(kMinTouchTarget, 50),
        shape: controlShape,
        textStyle: font(15, FontWeight.w700, Colors.white),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: BColors.green,
        minimumSize: const Size(kMinTouchTarget, 50),
        side: const BorderSide(color: BColors.line, width: 1.5),
        shape: controlShape,
        textStyle: font(14, FontWeight.w700, BColors.green),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      hintStyle: font(14, FontWeight.w500, BColors.s400),
      border: inputBorder(BColors.s200, 1.5),
      enabledBorder: inputBorder(BColors.s200, 1.5),
      focusedBorder: inputBorder(BColors.green, 1.5),
      errorBorder: inputBorder(BColors.danger, 1.5),
      focusedErrorBorder: inputBorder(BColors.danger, 1.5),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(BRadius.card),
        side: const BorderSide(color: BColors.line),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: BColors.cream,
      side: BorderSide.none,
      labelStyle: font(null, FontWeight.w600, BColors.greenDark),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: BColors.mint,
      labelTextStyle: WidgetStateProperty.resolveWith((s) {
        final selected = s.contains(WidgetState.selected);
        return font(
          12,
          selected ? FontWeight.w700 : FontWeight.w500,
          selected ? BColors.green : BColors.muted,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          color: s.contains(WidgetState.selected)
              ? BColors.green
              : BColors.muted,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: BColors.green,
        textStyle: font(14, FontWeight.w700, BColors.green),
      ),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: BColors.s500,
      titleTextStyle: font(14, FontWeight.w700, BColors.s900),
      subtitleTextStyle: font(12, FontWeight.w500, BColors.s500),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(BRadius.control),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? BColors.green : BColors.s300,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titleTextStyle: font(18, FontWeight.w800, BColors.s900),
      contentTextStyle: font(14, FontWeight.w500, BColors.s700),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: BColors.s900,
      contentTextStyle: font(14, FontWeight.w600, Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dividerTheme: const DividerThemeData(color: BColors.line, space: 1),
  );
}
