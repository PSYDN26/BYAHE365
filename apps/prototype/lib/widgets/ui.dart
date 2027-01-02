import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

export 'package:font_awesome_flutter/font_awesome_flutter.dart';

typedef FA = FontAwesomeIcons;

/// Font Awesome icon, same icons as the React app.
Widget fa(FaIconData icon, {double size = 16, Color? color}) =>
    FaIcon(icon, size: size, color: color);

TextStyle ts(
  double size, {
  FontWeight w = FontWeight.w500,
  Color color = BColors.s900,
  double? h,
  double? ls,
  FontStyle? style,
}) => TextStyle(
  fontSize: size,
  fontWeight: w,
  color: color,
  height: h,
  letterSpacing: ls,
  fontStyle: style,
);

const w5 = FontWeight.w500,
    w6 = FontWeight.w600,
    w7 = FontWeight.w700,
    w8 = FontWeight.w800,
    w9 = FontWeight.w800;

/// Logo mark (recolored SVG) + "Byahe365" wordmark with orange 365.
class Wordmark extends StatelessWidget {
  final double logo, text;
  final Color color;
  final bool whiteLogo;
  const Wordmark({
    super.key,
    this.logo = 32,
    this.text = 18,
    this.color = BColors.s900,
    this.whiteLogo = false,
  });
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (tealPalette && !(whiteLogo || color == Colors.white))
        Image.asset(
          'assets/brand/byahe365-logo-gradient.png',
          height: logo,
          filterQuality: FilterQuality.medium,
        )
      else
        SvgPicture.asset(
          'assets/brand/byahe365-logo-${whiteLogo || color == Colors.white ? 'white' : 'green'}.svg',
          width: logo,
          height: logo,
        ),
      SizedBox(width: logo * 0.25),
      if (tealPalette)
        BrandWord(text * 1.05)
      else
        Text.rich(
          TextSpan(
            text: 'Byahe',
            children: const [
              TextSpan(
                text: '365',
                style: TextStyle(color: BColors.orange),
              ),
            ],
          ),
          style: ts(text, w: w9, color: color, ls: -0.2),
        ),
    ],
  );
}

/// Sherwin's pattern word mark (teal BYA + orange HE365), Dec 18.
/// Used in the teal palette build.
class BrandWord extends StatelessWidget {
  final double height;
  const BrandWord(this.height, {super.key});
  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/brand/byahe365-wordmark.png',
    height: height,
    filterQuality: FilterQuality.medium,
  );
}

class LogoMark extends StatelessWidget {
  final double size;
  final bool white;
  const LogoMark(this.size, {super.key, this.white = false});
  @override
  Widget build(BuildContext context) => tealPalette && !white
      ? Image.asset(
          'assets/brand/byahe365-logo-gradient.png',
          height: size,
          filterQuality: FilterQuality.medium,
        )
      : SvgPicture.asset(
          'assets/brand/byahe365-logo-${white ? 'white' : 'green'}.svg',
          width: size,
          height: size,
        );
}

/// White rounded card with the light border + soft shadow used across React pages.
class Box extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final Color color;
  final Color? border;
  final VoidCallback? onTap;
  final List<BoxShadow>? shadow;
  final Gradient? gradient;
  const Box({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 16,
    this.color = Colors.white,
    this.border = BColors.s100,
    this.onTap,
    this.shadow,
    this.gradient,
  });
  @override
  Widget build(BuildContext context) {
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: gradient == null ? color : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(radius),
        border: border == null ? null : Border.all(color: border!),
        boxShadow:
            shadow ??
            const [
              BoxShadow(
                color: Color(0x0A000000),
                blurRadius: 8,
                offset: Offset(0, 1),
              ),
            ],
      ),
      child: child,
    );
    if (onTap == null) return box;
    return GestureDetector(
      onTap: onTap,
      child: MouseRegion(cursor: SystemMouseCursors.click, child: box),
    );
  }
}

/// Uppercase small label ("ACCOUNT INFO", "QUICK ACTIONS").
class Eyebrow extends StatelessWidget {
  final String text;
  final Color color;
  const Eyebrow(this.text, {super.key, this.color = BColors.s400});
  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: ts(11, w: w8, color: color, ls: 1),
  );
}

/// Small rounded status chip ("Pending", "On the Way").
class Chip2 extends StatelessWidget {
  final String text;
  final Color bg, fg;
  final double size;
  final double radius;
  const Chip2(
    this.text, {
    super.key,
    required this.bg,
    required this.fg,
    this.size = 11,
    this.radius = 999,
  });
  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(
      horizontal: size * 0.9,
      vertical: size * 0.35,
    ),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(radius),
    ),
    child: Text(
      text,
      style: ts(size, w: w8, color: fg),
    ),
  );
}

/// Square soft icon tile, like `width 36, borderRadius 10, background ${color}15`.
class IconTile extends StatelessWidget {
  final FaIconData icon;
  final Color color;
  final double size, iconSize, radius;
  final Color? bg;
  const IconTile(
    this.icon, {
    super.key,
    this.color = BColors.green,
    this.size = 36,
    this.iconSize = 15,
    this.radius = 10,
    this.bg,
  });
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: bg ?? color.withValues(alpha: 0.09),
      borderRadius: BorderRadius.circular(radius),
    ),
    child: fa(icon, size: iconSize, color: color),
  );
}

/// Green gradient primary button (React "Sign In", "Place Order").
class GreenButton extends StatelessWidget {
  final String text;
  final VoidCallback? onTap;
  final FaIconData? icon;
  final double height;
  final Color? color;
  final Gradient? gradient;
  const GreenButton(
    this.text, {
    super.key,
    this.onTap,
    this.icon,
    this.height = 50,
    this.color,
    this.gradient,
  });
  @override
  Widget build(BuildContext context) {
    final g = color != null ? null : (gradient ?? BColors.grad);
    return GestureDetector(
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          height: height,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: onTap == null ? BColors.s300 : color,
            gradient: onTap == null ? null : g,
            borderRadius: BorderRadius.circular(14),
            boxShadow: onTap == null
                ? null
                : [
                    BoxShadow(
                      color: (color ?? BColors.green).withValues(alpha: 0.3),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                fa(icon!, size: 16, color: Colors.white),
                const SizedBox(width: 8),
              ],
              Text(
                text,
                style: ts(15, w: w8, color: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Orange gradient button (React "Grab Order", "Create Account").
const orangeGrad = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [BColors.orange, BColors.orangeDeep],
);

/// Square back button used on sub pages.
class BackBtn extends StatelessWidget {
  final VoidCallback? onTap;
  final bool dark;
  const BackBtn({super.key, this.onTap, this.dark = false});
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap ?? () => Navigator.maybePop(context),
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: dark ? const Color(0x8C000000) : BColors.s100,
          borderRadius: BorderRadius.circular(10),
        ),
        child: fa(
          FA.arrowLeft,
          size: 15,
          color: dark ? Colors.white : BColors.s700,
        ),
      ),
    ),
  );
}

/// White sticky page header with back button, title and subtitle (Cart, My Orders, Tracking).
class PageHead extends StatelessWidget {
  final String title;
  final String? sub;
  final Widget? trailing;
  final bool back;
  final VoidCallback? onBack;
  const PageHead(
    this.title, {
    super.key,
    this.sub,
    this.trailing,
    this.back = true,
    this.onBack,
  });
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(bottom: BorderSide(color: BColors.s100)),
    ),
    child: Row(
      children: [
        if (back) ...[BackBtn(onTap: onBack), const SizedBox(width: 12)],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: ts(back ? 16 : 18, w: w8)),
              if (sub != null) Text(sub!, style: ts(11, color: BColors.s400)),
            ],
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// iOS-like green toggle used on the rider status card and the merchant menu.
class Toggle extends StatelessWidget {
  final bool on;
  final ValueChanged<bool> onChanged;
  final Color onColor;
  final double w, h;
  const Toggle(
    this.on,
    this.onChanged, {
    super.key,
    this.onColor = BColors.green,
    this.w = 44,
    this.h = 26,
  });
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () => onChanged(!on),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: w,
      height: h,
      padding: const EdgeInsets.all(3),
      alignment: on ? Alignment.centerRight : Alignment.centerLeft,
      decoration: BoxDecoration(
        color: on ? onColor : BColors.s200,
        borderRadius: BorderRadius.circular(h),
      ),
      child: Container(
        width: h - 6,
        height: h - 6,
        decoration: const BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 3,
              offset: Offset(0, 1),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Rounded avatar with initials.
class Initials extends StatelessWidget {
  final String text;
  final double size;
  final Color color;
  const Initials(
    this.text, {
    super.key,
    this.size = 38,
    this.color = BColors.green,
  });
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    child: Text(
      text,
      style: ts(size * 0.34, w: w9, color: Colors.white),
    ),
  );
}

/// Simple text input styled like the React forms.
class Field extends StatelessWidget {
  final String? label;
  final String hint;
  final bool obscure;
  final int lines;
  final TextEditingController? controller;
  final String? initial;
  const Field({
    super.key,
    this.label,
    required this.hint,
    this.obscure = false,
    this.lines = 1,
    this.controller,
    this.initial,
  });
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (label != null) ...[
        Text(
          label!,
          style: ts(12, w: w7, color: BColors.s700),
        ),
        const SizedBox(height: 6),
      ],
      TextFormField(
        controller: controller,
        initialValue: controller == null ? initial : null,
        obscureText: obscure,
        maxLines: lines,
        style: ts(14),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: ts(14, color: BColors.s400),
          filled: true,
          fillColor: Colors.white,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 14,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: BColors.s200, width: 1.5),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: BColors.green, width: 1.5),
          ),
        ),
      ),
    ],
  );
}

/// Horizontal tabs with a green underline (restaurant menu, merchant orders).
class UnderTabs extends StatelessWidget {
  final List<String> tabs;
  final int index;
  final ValueChanged<int> onTap;
  final bool expand;
  final Map<int, int> counts;
  const UnderTabs(
    this.tabs,
    this.index,
    this.onTap, {
    super.key,
    this.expand = false,
    this.counts = const {},
  });
  @override
  Widget build(BuildContext context) {
    Widget tab(int i) => GestureDetector(
      onTap: () => onTap(i),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: i == index ? BColors.green : Colors.transparent,
                width: 2.5,
              ),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                tabs[i],
                style: ts(
                  13,
                  w: i == index ? w8 : w6,
                  color: i == index ? BColors.green : BColors.s500,
                ),
              ),
              if ((counts[i] ?? 0) > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: BColors.orange,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '${counts[i]}',
                    style: ts(10, w: w9, color: Colors.white),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: BColors.s100)),
      ),
      child: expand
          ? Row(
              children: [
                for (var i = 0; i < tabs.length; i++) Expanded(child: tab(i)),
              ],
            )
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [for (var i = 0; i < tabs.length; i++) tab(i)],
              ),
            ),
    );
  }
}

/// Round chip filter row ("All", "Fastfood", ...).
class ChipRow extends StatelessWidget {
  final List<String> items;
  final int index;
  final ValueChanged<int> onTap;
  final EdgeInsets padding;
  final List<FaIconData?>? icons;
  const ChipRow(
    this.items,
    this.index,
    this.onTap, {
    super.key,
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 4),
    this.icons,
  });
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: padding,
    child: Row(
      children: [
        for (var i = 0; i < items.length; i++)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              onTap: () => onTap(i),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: i == index ? BColors.green : Colors.white,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: i == index ? BColors.green : BColors.s200,
                      width: 1.5,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icons?[i] != null) ...[
                        fa(
                          icons![i]!,
                          size: 11,
                          color: i == index ? Colors.white : BColors.s500,
                        ),
                        const SizedBox(width: 6),
                      ],
                      Text(
                        items[i],
                        style: ts(
                          13,
                          w: w7,
                          color: i == index ? Colors.white : BColors.s600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Label / value row for summaries.
class KV extends StatelessWidget {
  final String k, v;
  final bool bold;
  final Color? vColor;
  const KV(this.k, this.v, {super.key, this.bold = false, this.vColor});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            k,
            style: bold ? ts(15, w: w8) : ts(13, color: BColors.s500),
          ),
        ),
        Text(
          v,
          style: bold
              ? ts(16, w: w9, color: vColor ?? BColors.green)
              : ts(13, w: w6, color: vColor ?? BColors.s700),
        ),
      ],
    ),
  );
}

void snack(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: BColors.s900,
        content: Text(
          msg,
          style: ts(13, w: w6, color: Colors.white),
        ),
      ),
    );
}

/// Page route without animation, so the shell looks fixed like the React SPA.
Route<T> instant<T>(Widget page) => PageRouteBuilder<T>(
  pageBuilder: (_, _, _) => page,
  transitionDuration: Duration.zero,
  reverseTransitionDuration: Duration.zero,
);
