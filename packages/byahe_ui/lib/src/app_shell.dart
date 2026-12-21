import 'dart:ui' as ui;

import 'package:byahe_ui/src/brand.dart';
import 'package:byahe_ui/src/kit.dart';
import 'package:byahe_ui/src/tokens.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// One item of the floating pill menu.
@immutable
class PillNavItem {
  const PillNavItem(this.icon, this.label, {this.center = false});

  final FaIconData icon;
  final String label;

  /// The bigger middle button (Home).
  final bool center;
}

/// Approved mobile shell: white blurred header with the brand, and the
/// floating pill menu at the bottom. The pill sits in its own strip so it
/// never covers page content.
class MobileShell extends StatelessWidget {
  const MobileShell({
    required this.items,
    required this.index,
    required this.onSelect,
    required this.child,
    this.actions = const [],
    this.badge,
    super.key,
  });

  final List<PillNavItem> items;
  final int index;
  final ValueChanged<int> onSelect;
  final Widget child;

  /// Header buttons on the right (avatar, alerts).
  final List<Widget> actions;

  /// Small role label next to the brand ("RIDER").
  final String? badge;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: BColors.bg,
    appBar: PreferredSize(
      preferredSize: const Size.fromHeight(56),
      child: ClipRect(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            decoration: const BoxDecoration(
              color: Color(0xEBFFFFFF),
              border: Border(bottom: BorderSide(color: Color(0xB3E2E8F0))),
            ),
            child: SafeArea(
              bottom: false,
              child: SizedBox(
                height: 56,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      const BrandLockup(size: 30),
                      if (badge != null) ...[
                        const SizedBox(width: BSpace.sm),
                        Tag(
                          badge!.toUpperCase(),
                          foreground: BColors.green,
                          size: 10,
                        ),
                      ],
                      const Spacer(),
                      for (final a in actions) ...[
                        const SizedBox(width: BSpace.sm),
                        a,
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
    body: child,
    bottomNavigationBar: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
        child: Center(
          heightFactor: 1,
          child: PillNav(items: items, index: index, onSelect: onSelect),
        ),
      ),
    ),
  );
}

/// The floating pill menu (icons, active item in the teal gradient).
class PillNav extends StatelessWidget {
  const PillNav({
    required this.items,
    required this.index,
    required this.onSelect,
    super.key,
  });

  final List<PillNavItem> items;
  final int index;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(BRadius.pill),
      boxShadow: const [
        BoxShadow(
          color: Color(0x1F0F172A),
          blurRadius: 40,
          offset: Offset(0, 12),
        ),
        BoxShadow(
          color: Color(0x140F172A),
          blurRadius: 16,
          offset: Offset(0, 4),
        ),
      ],
    ),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(BRadius.pill),
        border: Border.all(color: BColors.s100),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < items.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: _PillButton(
                item: items[i],
                active: i == index,
                onTap: () => onSelect(i),
              ),
            ),
        ],
      ),
    ),
  );
}

class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.item,
    required this.active,
    required this.onTap,
  });

  final PillNavItem item;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final size = item.center ? 52.0 : 46.0;
    return Tooltip(
      message: item.label,
      child: Semantics(
        button: true,
        selected: active,
        label: item.label,
        child: InkResponse(
          onTap: onTap,
          radius: size / 2,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: active ? BColors.grad : null,
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: BColors.green.withValues(alpha: 0.33),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: FaIcon(
              item.icon,
              size: item.center ? 20 : 16,
              color: active ? Colors.white : BColors.s500,
            ),
          ),
        ),
      ),
    );
  }
}

/// Round avatar button for the header (opens the profile).
class AvatarButton extends StatelessWidget {
  const AvatarButton({required this.name, required this.onTap, super.key});

  final String name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'My profile',
    child: InkResponse(
      onTap: onTap,
      radius: 24,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: BColors.green.withValues(alpha: 0.31),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: InitialsAvatar(name),
      ),
    ),
  );
}

/// Section title with an optional subtitle and "See all".
class SectionHead extends StatelessWidget {
  const SectionHead(this.title, {this.subtitle, this.onAll, super.key});

  final String title;
  final String? subtitle;
  final VoidCallback? onAll;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: bText(15, weight: FontWeight.w800)),
              if (subtitle != null)
                Text(subtitle!, style: bText(11, color: BColors.s400)),
            ],
          ),
        ),
        if (onAll != null)
          TextButton(
            onPressed: onAll,
            child: Text(
              'See all',
              style: bText(12, weight: FontWeight.w700, color: BColors.green),
            ),
          ),
      ],
    ),
  );
}
