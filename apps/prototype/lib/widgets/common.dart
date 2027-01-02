import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/theme.dart';
import '../data/mock.dart';

class Logo extends StatelessWidget {
  final double size;
  final bool white;
  final bool wordmark;
  const Logo({
    super.key,
    this.size = 36,
    this.white = false,
    this.wordmark = true,
  });

  @override
  Widget build(BuildContext context) {
    final mark = SvgPicture.asset(
      white
          ? 'assets/brand/byahe365-logo-white.svg'
          : (tealPalette
                ? 'assets/brand/byahe365-logo-teal.svg'
                : 'assets/brand/byahe365-logo-green.svg'),
      width: size,
      height: size,
    );
    if (!wordmark) return mark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        SizedBox(width: size * 0.25),
        Text(
          'Byahe365',
          style: TextStyle(
            fontSize: size * 0.55,
            fontWeight: FontWeight.w800,
            color: white ? Colors.white : BColors.greenDark,
            letterSpacing: -0.3,
          ),
        ),
      ],
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 20, 0, 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: BColors.ink,
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

class Pill extends StatelessWidget {
  final String text;
  final Color bg, fg;
  final IconData? icon;
  const Pill(
    this.text, {
    super.key,
    this.bg = BColors.mint,
    this.fg = BColors.green,
    this.icon,
  });
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(99),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 4),
        ],
        Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: fg,
          ),
        ),
      ],
    ),
  );
}

Pill statusPill(OrderStatus s) {
  switch (s) {
    case OrderStatus.pending:
      return Pill(
        s.label,
        bg: BColors.cream,
        fg: BColors.orangeText,
        icon: Icons.schedule,
      );
    case OrderStatus.delivered:
      return Pill(
        s.label,
        bg: const Color(0xFFDCFAE6),
        fg: const Color(0xFF067647),
        icon: Icons.check,
      );
    case OrderStatus.cancelled:
      return Pill(s.label, bg: const Color(0xFFFEE4E2), fg: BColors.danger);
    default:
      return Pill(s.label, icon: Icons.delivery_dining);
  }
}

/// Orange call-to-action button: big bold text only (contrast rule).
class OrangeButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  final IconData? icon;
  const OrangeButton(this.text, {super.key, this.onPressed, this.icon});
  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: onPressed,
    icon: icon != null ? Icon(icon) : const SizedBox.shrink(),
    label: Text(
      text,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
    ),
    style: FilledButton.styleFrom(
      backgroundColor: BColors.orange,
      minimumSize: const Size.fromHeight(54),
    ),
  );
}

class InfoRow extends StatelessWidget {
  final String label, value;
  final bool bold;
  final Color? color;
  const InfoRow(
    this.label,
    this.value, {
    super.key,
    this.bold = false,
    this.color,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: bold ? BColors.ink : BColors.muted,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            color: color ?? BColors.ink,
            fontSize: bold ? 16 : 14,
          ),
        ),
      ],
    ),
  );
}

void toast(
  BuildContext context,
  String msg, {
  IconData icon = Icons.notifications_active,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: BColors.greenDark,
        content: Row(
          children: [
            Icon(icon, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(msg)),
          ],
        ),
      ),
    );
}

/// A push notification look-alike that slides from the top.
void showPushBanner(BuildContext context, String title, String body) =>
    showPushBannerOn(Overlay.of(context), title, body);

OverlayEntry? _banner;

void showPushBannerOn(OverlayState overlay, String title, String body) {
  final old = _banner;
  _banner = null;
  if (old != null) old.remove();
  late OverlayEntry e;
  e = OverlayEntry(
    builder: (_) => Positioned(
      top: 10,
      left: 10,
      right: 10,
      child: SafeArea(
        child: Material(
          color: Colors.transparent,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: -80, end: 0),
            duration: const Duration(milliseconds: 280),
            builder: (_, v, child) =>
                Transform.translate(offset: Offset(0, v), child: child),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: const [
                  BoxShadow(color: Color(0x33000000), blurRadius: 18),
                ],
              ),
              child: Row(
                children: [
                  const Logo(size: 30, wordmark: false),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          body,
                          style: const TextStyle(
                            fontSize: 13,
                            color: BColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Text(
                    'now',
                    style: TextStyle(fontSize: 11, color: BColors.muted),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  overlay.insert(e);
  _banner = e;
  Future.delayed(const Duration(seconds: 3), () {
    if (_banner == e) {
      _banner = null;
      e.remove();
    }
  });
}

Future<bool> confirmDialog(
  BuildContext context,
  String title,
  String body, {
  String ok = 'Yes',
  bool danger = false,
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: danger
              ? FilledButton.styleFrom(
                  backgroundColor: BColors.danger,
                  minimumSize: const Size(80, 44),
                )
              : FilledButton.styleFrom(minimumSize: const Size(80, 44)),
          onPressed: () => Navigator.pop(c, true),
          child: Text(ok),
        ),
      ],
    ),
  );
  return r ?? false;
}
