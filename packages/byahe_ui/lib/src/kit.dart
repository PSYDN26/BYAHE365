import 'package:byahe_ui/src/header_status.dart';
import 'package:byahe_ui/src/palette.dart';
import 'package:byahe_ui/src/tokens.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// Font Awesome icon set (approved prototype uses Font Awesome everywhere).
typedef FA = FontAwesomeIcons;

/// Text style on the brand font. Size first, like the prototype `ts()`.
/// Always dark text: on screens with a dark theme use `context.bText`.
TextStyle bText(
  double size, {
  FontWeight weight = FontWeight.w500,
  Color color = BColors.s900,
  double? height,
  double? letterSpacing,
}) => TextStyle(
  fontFamily: kBrandFont,
  package: kUiPackage,
  fontSize: size,
  fontWeight: weight,
  color: color,
  height: height,
  letterSpacing: letterSpacing,
);

/// Orange gradient for the main call to action (10% accent).
const LinearGradient kOrangeGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [BColors.orange, BColors.orangeDeep],
);

/// White rounded card with a light border and soft shadow.
class BCard extends StatelessWidget {
  const BCard({
    required this.child,
    this.padding = const EdgeInsets.all(BSpace.lg),
    this.radius = 16,
    this.color,
    this.border,
    this.bordered = true,
    this.onTap,
    this.gradient,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  /// Fill; the theme surface when null.
  final Color? color;

  /// Border colour; a light line when null.
  final Color? border;
  final bool bordered;
  final VoidCallback? onTap;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    final box = Ink(
      decoration: BoxDecoration(
        color: gradient == null ? color ?? context.colors.surface : null,
        gradient: gradient,
        borderRadius: shape,
        border: bordered
            ? Border.all(color: border ?? context.colors.s100)
            : null,
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 8,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Padding(padding: padding, child: child),
    );
    return Material(
      type: MaterialType.transparency,
      child: onTap == null
          ? box
          : InkWell(borderRadius: shape, onTap: onTap, child: box),
    );
  }
}

/// Small uppercase section label ("ACCOUNT INFO").
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {this.color, super.key});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: context.bText(
      11,
      weight: FontWeight.w800,
      color: color ?? context.colors.s400,
      letterSpacing: 1,
    ),
  );
}

/// Small rounded label chip ("Pending", "On the way").
class Tag extends StatelessWidget {
  const Tag(
    this.text, {
    this.background,
    this.foreground,
    this.size = 11,
    super.key,
  });

  final String text;
  final Color? background;
  final Color? foreground;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(
      horizontal: size * 0.9,
      vertical: size * 0.35,
    ),
    decoration: BoxDecoration(
      color: background ?? context.colors.mint,
      borderRadius: BorderRadius.circular(BRadius.pill),
    ),
    child: Text(
      text,
      style: context.bText(
        size,
        weight: FontWeight.w800,
        color: foreground ?? context.colors.greenDark,
      ),
    ),
  );
}

/// Soft square icon tile.
class IconTile extends StatelessWidget {
  const IconTile(
    this.icon, {
    this.color,
    this.size = 36,
    this.iconSize = 15,
    this.radius = 10,
    this.background,
    super.key,
  });

  final FaIconData icon;
  final Color? color;
  final double size;
  final double iconSize;
  final double radius;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final fg = color ?? context.colors.green;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background ?? fg.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: FaIcon(icon, size: iconSize, color: fg),
    );
  }
}

/// Square back button for sub pages and photo headers.
class BackSquare extends StatelessWidget {
  const BackSquare({this.onTap, this.dark = false, super.key});

  final VoidCallback? onTap;

  /// On photos: dark see-through square with a white arrow.
  final bool dark;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Back',
    child: Material(
      color: dark ? const Color(0x8C000000) : context.colors.s100,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap ?? () => Navigator.maybePop(context),
        child: SizedBox.square(
          dimension: 40,
          child: Center(
            child: FaIcon(
              FA.arrowLeft,
              size: 15,
              color: dark ? Colors.white : context.colors.s700,
            ),
          ),
        ),
      ),
    ),
  );
}

/// White page header with back button, title and subtitle.
class PageHead extends StatelessWidget {
  const PageHead(
    this.title, {
    this.subtitle,
    this.trailing,
    this.back = true,
    this.onBack,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final bool back;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
    decoration: BoxDecoration(
      color: context.colors.surface,
      border: Border(bottom: BorderSide(color: context.colors.s100)),
    ),
    child: Row(
      children: [
        if (back) ...[
          BackSquare(onTap: onBack),
          const SizedBox(width: BSpace.md),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: context.bText(back ? 16 : 18, weight: FontWeight.w800),
              ),
              if (subtitle != null)
                Text(
                  subtitle!,
                  style: context.bText(11, color: context.colors.s400),
                ),
            ],
          ),
        ),
        if (HeaderStatus.isSet(context)) const SizedBox(width: BSpace.sm),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [const HeaderStatus(), ?trailing],
        ),
      ],
    ),
  );
}

/// Label above a field, as in the approved forms.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.label, {required this.child, super.key});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        label,
        style: context.bText(
          12,
          weight: FontWeight.w700,
          color: context.colors.s700,
        ),
      ),
      const SizedBox(height: 6),
      child,
    ],
  );
}

/// Round filter chips in a row ("All", "Fast food").
class ChipRow extends StatelessWidget {
  const ChipRow(
    this.items,
    this.index,
    this.onTap, {
    this.icons,
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 4),
    super.key,
  });

  final List<String> items;
  final int index;
  final ValueChanged<int> onTap;
  final List<FaIconData?>? icons;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: padding,
    child: Row(
      children: [
        for (var i = 0; i < items.length; i++)
          Padding(
            padding: const EdgeInsets.only(right: BSpace.sm),
            child: _Pill(
              selected: i == index,
              label: items[i],
              icon: icons == null ? null : icons![i],
              onTap: () => onTap(i),
            ),
          ),
      ],
    ),
  );
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.selected,
    required this.label,
    required this.onTap,
    this.icon,
  });

  final bool selected;
  final String label;
  final FaIconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : context.colors.s600;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? context.colors.fill : context.colors.surface,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? context.colors.green : context.colors.s200,
            width: 1.5,
          ),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    FaIcon(icon, size: 11, color: fg),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    label,
                    style: context.bText(
                      13,
                      weight: FontWeight.w700,
                      color: fg,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tabs with a teal underline (store menu, merchant orders).
class UnderTabs extends StatelessWidget {
  const UnderTabs(
    this.tabs,
    this.index,
    this.onTap, {
    this.expand = false,
    this.counts = const {},
    super.key,
  });

  final List<String> tabs;
  final int index;
  final ValueChanged<int> onTap;
  final bool expand;

  /// Orange count badge per tab index.
  final Map<int, int> counts;

  @override
  Widget build(BuildContext context) {
    Widget tab(int i) {
      final on = i == index;
      return InkWell(
        onTap: () => onTap(i),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: on ? context.colors.green : Colors.transparent,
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
                style: context.bText(
                  13,
                  weight: on ? FontWeight.w800 : FontWeight.w600,
                  color: on ? context.colors.green : context.colors.s500,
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
                    color: context.colors.orange,
                    borderRadius: BorderRadius.circular(BRadius.pill),
                  ),
                  child: Text(
                    '${counts[i]}',
                    style: context.bText(
                      10,
                      weight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Material(
      color: context.colors.surface,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: context.colors.s100)),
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
      ),
    );
  }
}

/// Label and value in one row, for summaries.
class KeyValueRow extends StatelessWidget {
  const KeyValueRow(
    this.label,
    this.value, {
    this.bold = false,
    this.valueColor,
    super.key,
  });

  final String label;
  final String value;
  final bool bold;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: BSpace.xs),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: bold
                ? context.bText(15, weight: FontWeight.w800)
                : context.bText(13, color: context.colors.s500),
          ),
        ),
        Text(
          value,
          style: bold
              ? context.bText(
                  16,
                  weight: FontWeight.w800,
                  color: valueColor ?? context.colors.green,
                )
              : context.bText(
                  13,
                  weight: FontWeight.w600,
                  color: valueColor ?? context.colors.s700,
                ),
        ),
      ],
    ),
  );
}

/// Round avatar with initials.
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar(
    this.name, {
    this.size = 38,
    this.color,
    super.key,
  });

  final String name;
  final double size;
  final Color? color;

  static String initialsOf(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    final letters = parts.take(2).map((p) => p[0].toUpperCase()).join();
    return letters.isEmpty ? '?' : letters;
  }

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: color ?? context.colors.fill,
      shape: BoxShape.circle,
    ),
    child: Text(
      initialsOf(name),
      style: context.bText(
        size * 0.34,
        weight: FontWeight.w800,
        color: Colors.white,
      ),
    ),
  );
}

/// Service chips under the brand ("Food", "Express", "Pasalubong").
class ServiceChips extends StatelessWidget {
  const ServiceChips({super.key});

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: BSpace.sm,
    runSpacing: BSpace.sm,
    alignment: WrapAlignment.center,
    children: [
      for (final (icon, label) in const [
        (FA.utensils, 'Food'),
        (FA.boxOpen, 'Express'),
        (FA.gift, 'Pasalubong'),
      ])
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: context.colors.mint,
            borderRadius: BorderRadius.circular(BRadius.pill),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FaIcon(icon, size: 12, color: context.colors.green),
              const SizedBox(width: 6),
              Text(
                label,
                style: context.bText(
                  12,
                  weight: FontWeight.w700,
                  color: context.colors.greenDark,
                ),
              ),
            ],
          ),
        ),
    ],
  );
}
