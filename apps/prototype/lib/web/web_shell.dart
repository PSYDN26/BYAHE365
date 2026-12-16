import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../widgets/common.dart';

class NavItem {
  final String label;
  final IconData icon;
  final Widget Function() page;
  final int badge;
  const NavItem(this.label, this.icon, this.page, {this.badge = 0});
}

/// Web portal layout: dark green side menu, white content.
class WebShell extends StatefulWidget {
  final String roleLabel, userName;
  final List<NavItem> items;
  final VoidCallback onLogout;
  final Widget? topBanner;
  const WebShell({super.key, required this.roleLabel, required this.userName, required this.items, required this.onLogout, this.topBanner});
  @override
  State<WebShell> createState() => _WebShellState();
}

class _WebShellState extends State<WebShell> {
  int sel = 0;
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width > 900;
    final menu = Container(
      width: wide ? 240 : 72,
      color: BColors.greenDark,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 20, 18, 6),
              child: wide ? const Logo(size: 30, white: true) : const Logo(size: 30, white: true, wordmark: false),
            ),
            if (wide)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: Text(
                  widget.roleLabel,
                  style: const TextStyle(color: Colors.white60, fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            for (var i = 0; i < widget.items.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                child: Material(
                  color: sel == i ? Colors.white.withValues(alpha: 0.12) : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() => sel = i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      child: Row(
                        children: [
                          Badge(
                            isLabelVisible: widget.items[i].badge > 0,
                            label: Text('${widget.items[i].badge}'),
                            backgroundColor: BColors.orange,
                            child: Icon(widget.items[i].icon, color: sel == i ? Colors.white : Colors.white70, size: 22),
                          ),
                          if (wide) ...[
                            const SizedBox(width: 12),
                            Text(
                              widget.items[i].label,
                              style: TextStyle(color: sel == i ? Colors.white : Colors.white70, fontWeight: sel == i ? FontWeight.w700 : FontWeight.w500),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.all(10),
              child: ListTile(
                dense: true,
                leading: const CircleAvatar(
                  radius: 16,
                  backgroundColor: BColors.greenLight,
                  child: Icon(Icons.person, color: Colors.white, size: 18),
                ),
                title: wide
                    ? Text(
                        widget.userName,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                      )
                    : null,
                subtitle: wide ? const Text('Log out', style: TextStyle(color: Colors.white60)) : null,
                onTap: widget.onLogout,
              ),
            ),
          ],
        ),
      ),
    );
    return Scaffold(
      body: Row(
        children: [
          menu,
          Expanded(
            child: Column(
              children: [
                if (widget.topBanner != null) widget.topBanner!,
                Expanded(child: widget.items[sel].page()),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class PageHeader extends StatelessWidget {
  final String title;
  final String? sub;
  final List<Widget> actions;
  const PageHeader(this.title, {super.key, this.sub, this.actions = const []});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(28, 26, 28, 16),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
              if (sub != null) Text(sub!, style: const TextStyle(color: BColors.muted)),
            ],
          ),
        ),
        ...actions,
      ],
    ),
  );
}

class StatTile extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final Color color;
  const StatTile(this.label, this.value, this.icon, {super.key, this.color = BColors.green});
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
            child: Icon(icon, color: color),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                Text(label, style: const TextStyle(color: BColors.muted, fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Responsive grid of tiles.
Widget tileGrid(List<Widget> tiles, {double min = 220}) => LayoutBuilder(
  builder: (c, k) {
    final n = (k.maxWidth / min).floor().clamp(1, tiles.length);
    final w = (k.maxWidth - (n - 1) * 14) / n;
    return Wrap(
      spacing: 14,
      runSpacing: 14,
      children: [for (final t in tiles) SizedBox(width: w, child: t)],
    );
  },
);
