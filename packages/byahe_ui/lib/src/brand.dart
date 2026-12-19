import 'package:byahe_ui/src/tokens.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// Gradient B-pin logo mark. Use [white] on dark or photo backgrounds.
class LogoMark extends StatelessWidget {
  const LogoMark({this.size = 48, this.white = false, super.key});

  final double size;
  final bool white;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Byahe365',
    image: true,
    child: white
        ? SvgPicture.asset(
            'assets/brand/byahe365-logo-white.svg',
            package: kUiPackage,
            width: size,
            height: size,
          )
        : Image.asset(
            'assets/brand/byahe365-logo-gradient.png',
            package: kUiPackage,
            height: size,
          ),
  );
}

/// "BYAHE365" word mark (BYAHE teal, 365 orange).
class BrandWord extends StatelessWidget {
  const BrandWord({this.height = 28, super.key});

  final double height;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Image.asset(
      'assets/brand/byahe365-wordmark.png',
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
