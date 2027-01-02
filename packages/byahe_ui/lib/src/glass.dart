import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:byahe_ui/src/brand.dart';
import 'package:byahe_ui/src/kit.dart';
import 'package:byahe_ui/src/local_spots.dart';
import 'package:byahe_ui/src/palette.dart';
import 'package:byahe_ui/src/tokens.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Glass values, measured from Sherwin's two pictures of 2026-12-30
/// (phone and web landscape). Change them here only.
abstract final class BGlass {
  /// Tint over the blurred photo.
  static const tint = Color(0xFFDAD8D6);
  static const tintOpacity = 0.54;
  static const blur = 11.0;

  /// Long pages with small text (waiting page, delete account).
  static const solidOpacity = 0.9;

  /// Phone sheet: clear at the top, solid [sheet] after [fade] pixels.
  static const sheet = Color(0xFFF0F0EF);
  static const fade = 280.0;
  static const sheetFade = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color(0x8ADAD8D6),
      Color(0xA3DEDDDB),
      Color(0xC9E4E3E2),
      Color(0xEBE8E8E7),
      sheet,
    ],
    stops: [0, 0.35, 0.58, 0.81, 1],
  );

  static const line = Color(0x80FFFFFF);

  /// Fields: see-through on the web card, nearly white on the phone sheet.
  static const cardField = Color(0x59FFFFFF);
  static const cardFieldLine = Color(0x99FFFFFF);
  static const sheetField = Color(0xD9FAFAF9);
  static const sheetFieldLine = Color(0xFFDADBE7);
}

/// Tells the widgets inside a [GlassPage] which kind of glass they are on.
class GlassScope extends InheritedWidget {
  const GlassScope({required this.card, required super.child, super.key});

  /// True on the see-through card (web landscape), false on the phone sheet.
  final bool card;

  /// Body text: ink on the see-through card, else [soft].
  static Color text(BuildContext context, Color soft) =>
      cardOf(context) ?? false ? BColors.ink : soft;

  /// Null outside a [GlassPage].
  static bool? cardOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GlassScope>()?.card;

  @override
  bool updateShouldNotify(GlassScope oldWidget) => card != oldWidget.card;
}

/// Page of the start, log-in and account screens: a local photo with a glass
/// sheet from below (phone) or a glass card on the right (web landscape).
/// The outlined logo and word mark are part of the page.
class GlassPage extends StatelessWidget {
  const GlassPage({
    required this.child,
    this.spots = kSignInSpots,
    this.area = 'Oriental Mindoro',
    this.showBack = false,
    this.solid = false,
    super.key,
  });

  /// Content under the word mark.
  final Widget child;
  final List<LocalSpot> spots;
  final String area;
  final bool showBack;

  /// Nearly solid card on wide screens, for long pages with small text.
  final bool solid;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: BGlass.sheet,
    body: AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: LayoutBuilder(
        builder: (context, box) {
          final size = MediaQuery.sizeOf(context);
          final card =
              size.width >= 840 ||
              (size.width > size.height && size.width >= 600);
          return GlassScope(
            card: card && !solid,
            child: card ? _card(context, box) : _sheet(context, box, size),
          );
        },
      ),
    ),
  );

  Widget _content(double maxWidth) => Center(
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: _GlassFields(child: child),
    ),
  );

  Widget _card(BuildContext context, BoxConstraints box) {
    final safe = MediaQuery.paddingOf(context);
    final (w, h) = (box.maxWidth, box.maxHeight);
    // The card keeps its place in the picture: the photo is 16:9 and covers
    // the page, and the card sits over its calm right side.
    final photoW = math.max(w, h * 16 / 9);
    final photoH = photoW * 9 / 16;
    final edge = h < 600 ? 12.0 : 24.0;
    final right = math.max(edge + safe.right, photoW * 0.026);
    final top = math.max(edge + safe.top, (h - photoH) / 2 + photoH * 0.118);
    final bottom = math.max(
      edge + safe.bottom,
      h - ((h - photoH) / 2 + photoH * 0.957),
    );
    final width = (photoW * 0.342).clamp(380.0, 720.0);
    final radius = BorderRadius.circular(28);
    final logo = ((h - top - bottom) * 0.23).clamp(72.0, 190.0);
    return Stack(
      children: [
        Positioned.fill(child: LocalSpots(spots: spots, landscape: true)),
        Positioned(
          left: safe.left + math.max(16, w * 0.026),
          top: safe.top + math.max(12, h * 0.045),
          child: Row(
            children: [
              if (showBack) ...[
                const BackSquare(dark: true),
                const SizedBox(width: BSpace.md),
              ],
              AreaChip(area),
            ],
          ),
        ),
        Positioned(
          right: right,
          top: top,
          bottom: bottom,
          width: width,
          child: ClipRRect(
            borderRadius: radius,
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(
                sigmaX: BGlass.blur,
                sigmaY: BGlass.blur,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: solid
                      ? BGlass.sheet.withValues(alpha: BGlass.solidOpacity)
                      : BGlass.tint.withValues(alpha: BGlass.tintOpacity),
                  borderRadius: radius,
                  border: Border.all(color: BGlass.line),
                ),
                child: LayoutBuilder(
                  builder: (context, inner) => SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 24,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: math.max(0, inner.maxHeight - 48),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          LogoMark(size: logo, outlined: true),
                          SizedBox(height: logo * 0.04),
                          BrandWord(height: logo * 0.36, outlined: true),
                          _content(460),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _sheet(BuildContext context, BoxConstraints box, Size size) {
    final safe = MediaQuery.paddingOf(context);
    final logo = (size.height * 0.145).clamp(88.0, 150.0);
    final over = logo * 0.48;
    return Stack(
      children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: size.height * 0.6,
          child: LocalSpots(spots: spots),
        ),
        SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    BSpace.lg,
                    safe.top + BSpace.md,
                    BSpace.lg,
                    // Keeps part of the photo in view above long forms.
                    math.max(56, size.height * 0.12),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: AreaChip(area),
                        ),
                      ),
                      if (showBack)
                        const BackSquare(dark: true)
                      else
                        const SizedBox(height: 40),
                    ],
                  ),
                ),
                Stack(
                  children: [
                    Positioned.fill(top: over, child: const _SheetGlass()),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: size.height * 0.42 + over,
                        minWidth: double.infinity,
                      ),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          20,
                          0,
                          20,
                          safe.bottom + BSpace.lg,
                        ),
                        child: Column(
                          children: [
                            LogoMark(size: logo, outlined: true),
                            SizedBox(height: logo * 0.04),
                            BrandWord(height: logo * 0.34, outlined: true),
                            _content(420),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Rounded sheet: glass at the top that turns into solid [BGlass.sheet].
/// Only the top band is blurred, so a long form stays cheap on old phones.
class _SheetGlass extends StatelessWidget {
  const _SheetGlass();

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      const Positioned.fill(
        top: BGlass.fade - 1,
        child: ColoredBox(color: BGlass.sheet),
      ),
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        height: BGlass.fade,
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(
              sigmaX: BGlass.blur,
              sigmaY: BGlass.blur,
            ),
            child: const CustomPaint(
              foregroundPainter: _TopLine(),
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: BGlass.sheetFade),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

/// Light edge along the top of the sheet that fades out down the sides.
class _TopLine extends CustomPainter {
  const _TopLine();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTRB(0.5, 0.5, size.width - 0.5, size.height + 40),
        topLeft: const Radius.circular(28),
        topRight: const Radius.circular(28),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xB3FFFFFF), Color(0x00FFFFFF)],
          stops: [0, 0.5],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_TopLine oldDelegate) => false;
}

/// Field, link and text looks for forms on glass.
class _GlassFields extends StatelessWidget {
  const _GlassFields({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final card = GlassScope.cardOf(context) ?? false;
    final theme = Theme.of(context);
    final base = theme.inputDecorationTheme;
    final side = BorderSide(
      color: card ? BGlass.cardFieldLine : BGlass.sheetFieldLine,
      width: 1.2,
    );
    final line = OutlineInputBorder(
      borderRadius: BorderRadius.circular(BRadius.field),
      borderSide: side,
    );
    final icon = card ? BColors.s700 : BColors.s500;
    return Theme(
      data: theme.copyWith(
        inputDecorationTheme: base.copyWith(
          fillColor: card ? BGlass.cardField : BGlass.sheetField,
          border: line,
          enabledBorder: line,
          hintStyle: base.hintStyle?.copyWith(color: icon),
          helperStyle: context.bText(12, color: card ? BColors.ink : icon),
          // Dark red: the usual red does not read on see-through glass.
          errorStyle: card
              ? context.bText(
                  12,
                  weight: FontWeight.w800,
                  color: const Color(0xFF6B1010),
                )
              : null,
          prefixIconColor: icon,
          suffixIconColor: icon,
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: card ? BColors.ink : BColors.green,
            textStyle: context.bText(13, weight: FontWeight.w600),
            visualDensity: card ? VisualDensity.compact : null,
          ),
        ),
      ),
      child: child,
    );
  }
}
