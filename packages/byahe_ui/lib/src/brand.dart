import 'package:byahe_ui/src/tokens.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// Which logo mark an app shows.
enum BrandMark {
  /// Plain B-pin: customer app and web portals.
  standard,

  /// B-pin with a helmet: rider app.
  rider,
}

/// Sets the logo mark for every [LogoMark] below it. Without a scope, the
/// standard mark is used.
class BrandScope extends InheritedWidget {
  const BrandScope({required this.mark, required super.child, super.key});

  final BrandMark mark;

  static BrandMark of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BrandScope>()?.mark ??
      BrandMark.standard;

  @override
  bool updateShouldNotify(BrandScope oldWidget) => mark != oldWidget.mark;
}

/// Gradient logo mark. Use [white] on dark or photo backgrounds.
/// The nearest [BrandScope] picks the standard or the rider mark.
class LogoMark extends StatelessWidget {
  const LogoMark({
    this.size = 48,
    this.white = false,
    this.outlined = false,
    super.key,
  });

  final double size;
  final bool white;

  /// Gradient mark with a white outline, for glass over a photo.
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final rider = BrandScope.of(context) == BrandMark.rider;
    return Semantics(
      label: 'Byahe365',
      image: true,
      child: white && !rider && !outlined
          ? SvgPicture.asset(
              'assets/brand/byahe365-logo-white.svg',
              package: kUiPackage,
              width: size,
              height: size,
            )
          : Image.asset(
              switch ((rider, white)) {
                (true, _) when outlined =>
                  'assets/brand/byahe365-rider-logo-outline.webp',
                (false, _) when outlined =>
                  'assets/brand/byahe365-logo-outline.webp',
                (true, true) => 'assets/brand/byahe365-rider-logo-white.webp',
                (true, false) =>
                  'assets/brand/byahe365-rider-logo-gradient.webp',
                _ => 'assets/brand/byahe365-logo-gradient.webp',
              },
              package: kUiPackage,
              height: size,
            ),
    );
  }
}

/// "BYAHE365" word mark (BYAHE teal, 365 orange).
class BrandWord extends StatelessWidget {
  const BrandWord({this.height = 28, this.outlined = false, super.key});

  final double height;

  /// With a white outline, for glass over a photo.
  final bool outlined;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Image.asset(
      outlined
          ? 'assets/brand/byahe365-wordmark-outline.webp'
          : 'assets/brand/byahe365-wordmark.webp',
      package: kUiPackage,
      height: height,
    ),
  );
}

/// Logo mark + word mark in one row, for headers and start screens.
class BrandLockup extends StatelessWidget {
  const BrandLockup({this.size = 40, super.key});

  final double size;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      LogoMark(size: size),
      SizedBox(width: size * 0.25),
      BrandWord(height: size * 0.6),
    ],
  );
}
