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

/// One item of the web side menu.
@immutable
class SideNavItem {
  const SideNavItem(this.icon, this.label);

  final FaIconData icon;
  final String label;
}

/// A small icon button in the side menu footer (account, log out).
@immutable
class SideAction {
  const SideAction(this.icon, this.label, this.onTap);

  final FaIconData icon;
  final String label;
  final VoidCallback onTap;
}

/// Approved web shell: white 256 px side menu (brand, mode badge, items
/// with a mint active row, person footer). Under 900 px the menu moves
/// into a drawer behind a white app bar.
class DesktopShell extends StatelessWidget {
  const DesktopShell({
    required this.items,
    required this.index,
    required this.onSelect,
    required this.child,
    required this.name,
    this.subtitle,
    this.badge,
    this.badgeColor = BColors.orangeText,
    this.actions = const [],
    super.key,
  });

  final List<SideNavItem> items;
  final int index;
  final ValueChanged<int> onSelect;
  final Widget child;
  final String name;
  final String? subtitle;
  final String? badge;
  final Color badgeColor;
  final List<SideAction> actions;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final side = _SideMenu(shell: this, inDrawer: !wide);
    if (wide) {
      return Scaffold(
        backgroundColor: BColors.bg,
        body: Row(
          children: [
            side,
            Expanded(child: child),
          ],
        ),
      );
    }
    return Scaffold(
      backgroundColor: BColors.bg,
      appBar: AppBar(
        title: const BrandLockup(size: 30),
        actions: [
          for (final a in actions)
            IconButton(
              tooltip: a.label,
              onPressed: a.onTap,
              icon: FaIcon(a.icon, size: 16, color: BColors.s600),
            ),
        ],
      ),
      drawer: items.length < 2 ? null : Drawer(child: side),
      body: child,
    );
  }
}

class _SideMenu extends StatelessWidget {
  const _SideMenu({required this.shell, required this.inDrawer});

  final DesktopShell shell;
  final bool inDrawer;

  @override
  Widget build(BuildContext context) {
    final s = shell;
    return Container(
      width: 256,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(right: BorderSide(color: BColors.s200)),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: BColors.s100)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const BrandLockup(size: 36),
                  if (s.badge != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: s.badgeColor.withValues(alpha: 0.15),
                        border: Border.all(
                          color: s.badgeColor.withValues(alpha: 0.31),
                        ),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: s.badgeColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            s.badge!.toUpperCase(),
                            style: bText(
                              11,
                              weight: FontWeight.w700,
                              color: s.badgeColor,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 20, 12, 20),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
                    child: Text(
                      'MENU',
                      style: bText(
                        10,
                        weight: FontWeight.w700,
                        color: BColors.s400,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                  for (var i = 0; i < s.items.length; i++)
                    _SideRow(
                      item: s.items[i],
                      on: i == s.index,
                      onTap: () {
                        s.onSelect(i);
                        if (inDrawer) Navigator.maybePop(context);
                      },
                    ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 24),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: BColors.s100)),
              ),
              child: Row(
                children: [
                  InitialsAvatar(s.name, color: BColors.orange),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: bText(13, weight: FontWeight.w800),
                        ),
                        if (s.subtitle != null)
                          Text(
                            s.subtitle!,
                            style: bText(11, color: BColors.s500),
                          ),
                      ],
                    ),
                  ),
                  if (!inDrawer)
                    for (final a in s.actions)
                      IconButton(
                        tooltip: a.label,
                        onPressed: a.onTap,
                        icon: FaIcon(a.icon, size: 14, color: BColors.s500),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SideRow extends StatelessWidget {
  const _SideRow({required this.item, required this.on, required this.onTap});

  final SideNavItem item;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Semantics(
      selected: on,
      button: true,
      child: Material(
        color: on ? BColors.mint : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: on ? BColors.green : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: FaIcon(
                    item.icon,
                    size: 15,
                    color: on ? Colors.white : BColors.s500,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    item.label,
                    style: bText(
                      13,
                      weight: on ? FontWeight.w700 : FontWeight.w500,
                      color: on ? BColors.greenDark : BColors.s700,
                    ),
                  ),
                ),
                if (on)
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: BColors.orange,
                      shape: BoxShape.circle,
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

/// Web page frame: white head with title and subtitle, then the content in
/// a centred column (max 960 px) on the light page colour.
class WebPage extends StatelessWidget {
  const WebPage({
    required this.title,
    required this.child,
    this.subtitle,
    this.trailing,
    this.maxWidth = 960,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(bottom: BorderSide(color: BColors.s100)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: bText(20, weight: FontWeight.w900)),
                  if (subtitle != null)
                    Text(subtitle!, style: bText(12, color: BColors.s500)),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
      Expanded(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: child,
          ),
        ),
      ),
    ],
  );
}
