import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import 'ui.dart';

class NavDef {
  final FaIconData icon;
  final String label;
  final bool center;
  final Widget Function() page;
  const NavDef(this.icon, this.label, this.page, {this.center = false});
}

class Badge2 {
  final String label;
  final Color color;
  const Badge2(this.label, this.color);
}

/// Same as React AppShell: sticky blurred header + floating pill nav on mobile,
/// green sidebar on screens 768 px and wider.
class AppShell extends StatelessWidget {
  final List<NavDef> nav;
  final int active; // -1 = none
  final Widget child;
  final bool hideNav;
  final Badge2? badge;
  final String initials, name, byaheId;
  final int unread;
  final VoidCallback? onBell;
  final VoidCallback? onAvatar;
  final Color pageBg;
  const AppShell({
    super.key,
    required this.nav,
    required this.active,
    required this.child,
    this.hideNav = false,
    this.badge,
    this.initials = 'JD',
    this.name = 'Juan Dela Cruz',
    this.byaheId = 'BYAHE-C1029',
    this.unread = 0,
    this.onBell,
    this.onAvatar,
    this.pageBg = BColors.bg,
  });

  void _go(BuildContext context, int i) {
    if (i == active) return;
    Navigator.of(context).pushAndRemoveUntil(instant(nav[i].page()), (r) => false);
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.of(context).size.width >= 768;
    return desktop ? _desktop(context) : _mobile(context);
  }

  Widget _desktop(BuildContext context) => Scaffold(
    backgroundColor: pageBg,
    body: Row(
      children: [
        Container(
          width: 256,
          // Dark ink sidebar (same family as Admin): the teal/orange word mark and
          // the menu text stay readable, which they weren't on the teal gradient.
          decoration: const BoxDecoration(color: BColors.s900),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
                decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0x1AFFFFFF)))),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Wordmark(logo: 36, text: 20, color: Colors.white),
                    if (badge != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: badge!.color.withValues(alpha: 0.15),
                          border: Border.all(color: badge!.color.withValues(alpha: 0.31)),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(color: badge!.color, shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 5),
                            Text('${badge!.label.toUpperCase()} MODE', style: ts(11, w: w7, color: badge!.color, ls: 0.5)),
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
                      child: Text((badge?.label ?? 'Menu').toUpperCase(), style: ts(10, w: w7, color: const Color(0x80FFFFFF), ls: 1.2)),
                    ),
                    for (var i = 0; i < nav.length; i++) _sideItem(context, i),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0x1AFFFFFF)))),
                child: Row(
                  children: [
                    Initials(initials, size: 40, color: BColors.orange),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, style: ts(13, w: w8, color: Colors.white)),
                        Text(byaheId, style: ts(11, color: const Color(0x80FFFFFF))),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(child: child),
      ],
    ),
  );

  Widget _sideItem(BuildContext context, int i) {
    final on = i == active;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: on ? BColors.green : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _go(context, i),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: on ? const Color(0x38FFFFFF) : Colors.transparent, borderRadius: BorderRadius.circular(9)),
                  child: fa(nav[i].icon, size: 15, color: on ? Colors.white : const Color(0xB3FFFFFF)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(nav[i].label, style: ts(13, w: on ? w7 : w5, color: on ? Colors.white : const Color(0xD9FFFFFF))),
                ),
                if (on)
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(color: BColors.orange, shape: BoxShape.circle),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _mobile(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return Scaffold(
      backgroundColor: pageBg,
      body: Stack(
        children: [
          Column(
            children: [
              ClipRect(
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                  child: Container(
                    padding: EdgeInsets.only(top: top),
                    decoration: const BoxDecoration(
                      color: Color(0xEBFFFFFF),
                      border: Border(bottom: BorderSide(color: Color(0xB3E2E8F0))),
                    ),
                    child: SizedBox(
                      height: 56,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            const Wordmark(),
                            if (badge != null) ...[const SizedBox(width: 8), _mBadge()],
                            const Spacer(),
                            _bell(),
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: onAvatar,
                              child: Container(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  boxShadow: [BoxShadow(color: BColors.green.withValues(alpha: 0.31), blurRadius: 10, offset: const Offset(0, 4))],
                                ),
                                child: Initials(initials),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  child: Padding(padding: EdgeInsets.zero, child: child),
                ),
              ),
            ],
          ),
          if (!hideNav)
            Positioned(
              left: 0,
              right: 0,
              bottom: 32,
              child: Center(child: _pill(context)),
            ),
        ],
      ),
    );
  }

  Widget _mBadge() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: badge!.color.withValues(alpha: 0.08),
      border: Border.all(color: badge!.color.withValues(alpha: 0.25)),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 5,
          height: 5,
          decoration: BoxDecoration(color: badge!.color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(badge!.label.toUpperCase(), style: ts(10, w: w8, color: badge!.color, ls: 0.4)),
      ],
    ),
  );

  Widget _bell() => GestureDetector(
    onTap: onBell,
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: BColors.green.withValues(alpha: 0.03),
              border: Border.all(color: BColors.green.withValues(alpha: 0.15), width: 1.5),
            ),
            child: fa(FA.bell, size: 15, color: BColors.green),
          ),
          if (unread > 0)
            Positioned(
              top: 2,
              right: 2,
              child: Container(
                width: 14,
                height: 14,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: BColors.red,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: Text(unread > 9 ? '9+' : '$unread', style: ts(7, w: w9, color: Colors.white, h: 1)),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _pill(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(999),
      boxShadow: const [
        BoxShadow(color: Color(0x1F0F172A), blurRadius: 60, offset: Offset(0, 20)),
        BoxShadow(color: Color(0x140F172A), blurRadius: 16, offset: Offset(0, 4)),
      ],
    ),
    child: ClipRRect(
    borderRadius: BorderRadius.circular(999),
    child: BackdropFilter(
      filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xD9FFFFFF),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: const Color(0x99FFFFFF)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < nav.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1),
                child: Tooltip(
                  message: nav[i].label,
                  child: GestureDetector(
                    onTap: () => _go(context, i),
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        width: nav[i].center ? 52 : 44,
                        height: nav[i].center ? 52 : 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: i == active ? BColors.grad : null,
                          boxShadow: i == active ? [BoxShadow(color: BColors.green.withValues(alpha: 0.33), blurRadius: 14, offset: const Offset(0, 4))] : null,
                        ),
                        child: fa(nav[i].icon, size: nav[i].center ? 20 : 16, color: i == active ? Colors.white : BColors.s500),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
    ),
  );
}

/// Space at the bottom of scroll views so the floating nav does not cover content.
const navGap = SizedBox(height: 110);
