import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/mock.dart';
import '../geo/geo.dart';
import '../widgets/map_view.dart';
import '../widgets/ui.dart';

const _sidebar = BColors.s900;

class _Item {
  final FaIconData icon;
  final String label;
  final Widget Function() page;
  final bool ops;
  const _Item(this.icon, this.label, this.page, {this.ops = false});
}

final _groups = <(String, List<_Item>)>[
  (
    'Navigation',
    [
      _Item(FA.gauge, 'Dashboard', () => const AdminDashboard()),
      _Item(FA.fileCircleCheck, 'Applications', () => const AdminApplicationsPage()),
      _Item(FA.users, 'Users', () => const AdminUsersPage()),
      _Item(FA.solidBuilding, 'Organizations', () => const _Later('Organizations', 'Partner companies and branches.')),
      _Item(FA.scroll, 'Audit Log', () => const AdminAuditPage()),
      _Item(FA.shieldHalved, 'Permissions', () => const AdminPermissionsPage()),
    ],
  ),
  (
    'Food Ops',
    [
      _Item(FA.solidCircleDot, 'Live Orders', () => const AdminLiveOrdersPage(), ops: true),
      _Item(FA.personBiking, 'Riders', () => const AdminRidersPage(), ops: true),
      _Item(FA.route, 'Assignments', () => const _Later('Assignments', 'Manual rider assignment queue. Same as the React page.'), ops: true),
    ],
  ),
  (
    'Super Admin',
    [
      _Item(FA.diagramProject, 'Architecture', () => const _Later('Architecture', 'Module map. Kept in the React admin for now.')),
      _Item(FA.display, 'Presentation', () => const _Later('Presentation', 'Investor and tourism decks. Kept in the React admin for now.')),
    ],
  ),
];

/// React AdminShell: dark sidebar with groups, white top bar with title + date.
class AdminShell extends StatelessWidget {
  final String active, title;
  final Widget child;
  final VoidCallback? onExit;
  const AdminShell({super.key, required this.active, required this.title, required this.child, this.onExit});

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.of(context).size.width < 900;
    final side = _side(context, narrow);
    return Scaffold(
      backgroundColor: BColors.s50,
      drawer: narrow ? Drawer(backgroundColor: _sidebar, width: 240, child: side) : null,
      body: Row(
        children: [
          if (!narrow) side,
          Expanded(
            child: Column(
              children: [
                Container(
                  height: 64,
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(bottom: BorderSide(color: BColors.s200)),
                  ),
                  child: Row(
                    children: [
                      if (narrow)
                        Builder(
                          builder: (c) => IconButton(onPressed: () => Scaffold.of(c).openDrawer(), icon: fa(FA.bars, size: 16, color: BColors.s700)),
                        ),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: ts(15, w: w8)),
                            Text('BYAHE-A0001', style: ts(11, color: BColors.s400)),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(color: BColors.s100, borderRadius: BorderRadius.circular(8), border: Border.all(color: BColors.s200)),
                        child: Text('Dec 17, 2026', style: ts(11, w: w7, color: BColors.s600)),
                      ),
                    ],
                  ),
                ),
                Expanded(child: child),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _side(BuildContext context, bool narrow) => Container(
    width: 240,
    color: _sidebar,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0x14FFFFFF)))),
          child: Row(
            children: [
              const LogoMark(30, white: true),
              const SizedBox(width: 10),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    const TextSpan(
                      text: 'Byahe',
                      children: [TextSpan(text: '365', style: TextStyle(color: BColors.orange))],
                    ),
                    style: ts(16, w: w9, color: Colors.white),
                  ),
                  Text('ADMIN PANEL', style: ts(9, w: w8, color: const Color(0x66FFFFFF), ls: 1.2)),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
            children: [
              for (final g in _groups) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
                  child: Text(g.$1.toUpperCase(), style: ts(9, w: w8, color: const Color(0x59FFFFFF), ls: 1.4)),
                ),
                for (final it in g.$2) _item(context, it),
                const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Divider(height: 1, color: Color(0x14FFFFFF))),
              ],
              if (onExit != null)
                ListTile(
                  dense: true,
                  onTap: onExit,
                  leading: fa(FA.arrowLeft, size: 12, color: const Color(0x66FFFFFF)),
                  title: Text('Back to App', style: ts(12, color: const Color(0x66FFFFFF))),
                ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0x14FFFFFF)))),
          child: Row(
            children: [
              const Initials('AD', size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Admin Dela Cruz', style: ts(12, w: w8, color: Colors.white)),
                    Text('Super Admin', style: ts(10, w: w7, color: BColors.orange)),
                  ],
                ),
              ),
              fa(FA.rightFromBracket, size: 12, color: const Color(0x66FFFFFF)),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _item(BuildContext context, _Item it) {
    final on = it.label == active;
    final bg = on ? (it.ops ? BColors.orange.withValues(alpha: 0.18) : BColors.green.withValues(alpha: 0.8)) : Colors.transparent;
    final ic = on ? (it.ops ? BColors.orange : Colors.white) : const Color(0x66FFFFFF);
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () {
            if (Scaffold.maybeOf(context)?.isDrawerOpen ?? false) Navigator.pop(context);
            Navigator.of(context).pushAndRemoveUntil(instant(it.page()), (r) => false);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                SizedBox(width: 22, child: fa(it.icon, size: 14, color: ic)),
                const SizedBox(width: 10),
                Text(
                  it.label,
                  style: ts(13, w: on ? w8 : w5, color: on ? (it.ops ? BColors.orange : Colors.white) : const Color(0x99FFFFFF)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Widget _page(List<Widget> children, {String? title, String? sub, Widget? action}) => ListView(
  padding: const EdgeInsets.all(28),
  children: [
    if (title != null) ...[
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: ts(20, w: w8)),
                if (sub != null) ...[const SizedBox(height: 4), Text(sub, style: ts(13, color: BColors.s500))],
              ],
            ),
          ),
          ?action,
        ],
      ),
      const SizedBox(height: 20),
    ],
    ...children,
  ],
);

Widget _statCard(FaIconData icon, Color c, String v, String l, {String? note}) => Box(
  radius: 16,
  border: BColors.s200,
  shadow: const [],
  padding: const EdgeInsets.all(22),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          IconTile(icon, color: c, size: 42, iconSize: 17, radius: 12),
          const Spacer(),
          if (note != null) Text(note, style: ts(11, color: BColors.s400)),
        ],
      ),
      const SizedBox(height: 12),
      Text(v, style: ts(28, w: w9)),
      Text(l, style: ts(12, w: w7, color: BColors.s500)),
    ],
  ),
);

Widget _miniStat(FaIconData icon, Color c, String v, String l) => Box(
  radius: 14,
  border: BColors.s200,
  shadow: const [],
  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
  child: Row(
    children: [
      IconTile(icon, color: c, size: 30, iconSize: 12, radius: 8),
      const SizedBox(width: 10),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(v, style: ts(16, w: w9)),
          Text(l, style: ts(10, color: BColors.s400)),
        ],
      ),
    ],
  ),
);

Widget _wrapRow(List<Widget> items, {double min = 200}) => LayoutBuilder(
  builder: (c, k) {
    final n = (k.maxWidth / min).floor().clamp(1, items.length);
    final w = (k.maxWidth - 16 * (n - 1)) / n;
    return Wrap(spacing: 16, runSpacing: 16, children: [for (final i in items) SizedBox(width: w, child: i)]);
  },
);

/// Table card like the React admin tables.
class _Table extends StatelessWidget {
  final List<String> cols;
  final List<int> flex;
  final List<List<Widget>> rows;
  final Widget? header;
  const _Table(this.cols, this.flex, this.rows, {this.header});
  @override
  Widget build(BuildContext context) => Box(
    radius: 16,
    border: BColors.s200,
    shadow: const [],
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        ?header,
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: const BoxDecoration(
            color: BColors.s50,
            border: Border(
              bottom: BorderSide(color: BColors.s200),
              top: BorderSide(color: BColors.s100),
            ),
          ),
          child: Row(
            children: [
              for (var i = 0; i < cols.length; i++)
                Expanded(
                  flex: flex[i],
                  child: Text(cols[i].toUpperCase(), style: ts(10, w: w8, color: BColors.s400, ls: 0.8)),
                ),
            ],
          ),
        ),
        for (var r = 0; r < rows.length; r++)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: r == rows.length - 1 ? Colors.transparent : BColors.s100)),
            ),
            child: Row(
              children: [
                for (var i = 0; i < rows[r].length; i++)
                  Expanded(
                    flex: flex[i],
                    child: Align(alignment: Alignment.centerLeft, child: rows[r][i]),
                  ),
              ],
            ),
          ),
      ],
    ),
  );
}

Widget _two(String a, String b) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Text(a, style: ts(13, w: w8)),
    Text(b, style: ts(11, color: BColors.s400)),
  ],
);

Widget _tag(String t) => Chip2(t, bg: BColors.s100, fg: BColors.s700, radius: 6);
Widget _pending(String t) => Chip2(t.toUpperCase(), bg: const Color(0xFFFEF3C7), fg: const Color(0xFF92400E), size: 10, radius: 6);

Widget _btn(String t, VoidCallback onTap, {bool dark = true}) => GestureDetector(
  onTap: onTap,
  child: MouseRegion(
    cursor: SystemMouseCursors.click,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: dark ? BColors.green : BColors.s50,
        borderRadius: BorderRadius.circular(8),
        border: dark ? null : Border.all(color: BColors.s300),
      ),
      child: Text(t, style: ts(12, w: w8, color: dark ? Colors.white : BColors.green)),
    ),
  ),
);

String _role(String t) => switch (t) {
  'Delivery rider' => 'Delivery Rider',
  _ => t,
};

/// React AdminDashboard.
class AdminDashboard extends StatelessWidget {
  final VoidCallback? onExit;
  const AdminDashboard({super.key, this.onExit});
  @override
  Widget build(BuildContext context) => AdminShell(
    active: 'Dashboard',
    title: 'Dashboard',
    onExit: onExit,
    child: StatefulBuilder(
      builder: (context, setState) => _page([
        _wrapRow([
          _statCard(FA.users, BColors.blue, '1,284', 'Total Users'),
          _statCard(FA.solidClock, BColors.orange, '${applications.where((a) => a.status == 'pending').length}', 'Pending Applications'),
          _statCard(FA.solidHandshake, BColors.green, '42', 'Active Partners'),
          _statCard(FA.solidCalendar, BColors.purple, '7', 'Applications This Week', note: '7 days'),
        ]),
        const SizedBox(height: 28),
        _Table(
          const ['Applicant', 'Role', 'Status', 'Submitted', ''],
          const [3, 2, 2, 2, 1],
          [
            for (final a in applications)
              [
                _two(a.name, a.detail),
                _tag(_role(a.type)),
                _pending(a.status),
                Text(a.submitted, style: ts(13, color: BColors.s600)),
                _btn('Review', () => _review(context, a, () => setState(() {}))),
              ],
          ],
          header: Padding(
            padding: const EdgeInsets.all(22),
            child: Row(
              children: [
                Expanded(child: _two('Recent Applications', 'Latest partner applications across all roles')),
                _btn('View all', () => Navigator.of(context).pushAndRemoveUntil(instant(const AdminApplicationsPage()), (r) => false), dark: false),
              ],
            ),
          ),
        ),
      ]),
    ),
  );
}

Future<void> _review(BuildContext context, Application a, VoidCallback done) async {
  final r = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      backgroundColor: Colors.white,
      title: Text('Review application', style: ts(18, w: w9)),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _two(a.name, '${_role(a.type)} · ${a.detail}'),
            const SizedBox(height: 14),
            Row(
              children: [
                for (final d in ['ID photo', 'Selfie', a.type == 'Merchant' ? 'Business permit' : "Driver's license"])
                  Expanded(
                    child: Container(
                      height: 80,
                      margin: const EdgeInsets.only(right: 8),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: BColors.s100, borderRadius: BorderRadius.circular(10)),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          fa(FA.solidImage, size: 18, color: BColors.s400),
                          const SizedBox(height: 4),
                          Text(d, style: ts(10, color: BColors.s500)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, 'rejected'),
          child: Text('Reject', style: ts(13, w: w8, color: const Color(0xFFDC2626))),
        ),
        _btn('Approve', () => Navigator.pop(c, 'approved')),
      ],
    ),
  );
  if (r != null) {
    a.status = r;
    done();
  }
}

/// React AdminApplicationsPage.
class AdminApplicationsPage extends StatefulWidget {
  const AdminApplicationsPage({super.key});
  @override
  State<AdminApplicationsPage> createState() => _AdminApplicationsPageState();
}

class _AdminApplicationsPageState extends State<AdminApplicationsPage> {
  int tab = 1;
  static const tabs = ['All', 'Pending', 'Approved', 'Rejected'];
  @override
  Widget build(BuildContext context) {
    final list = applications.where((a) => tab == 0 || a.status == tabs[tab].toLowerCase()).toList();
    return AdminShell(
      active: 'Applications',
      title: 'Applications',
      child: _page(
        [
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(color: BColors.s100, borderRadius: BorderRadius.circular(12)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < tabs.length; i++)
                    GestureDetector(
                      onTap: () => setState(() => tab = i),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: i == tab ? Colors.white : Colors.transparent,
                          borderRadius: BorderRadius.circular(9),
                          boxShadow: i == tab ? const [BoxShadow(color: Color(0x14000000), blurRadius: 4)] : null,
                        ),
                        child: Text(tabs[i], style: ts(12, w: w8, color: i == tab ? BColors.s900 : BColors.s400)),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          _Table(
            const ['Applicant', 'Role', 'Status', 'Submitted', 'Action'],
            const [3, 2, 2, 2, 1],
            [
              for (final a in list)
                [
                  _two(a.name, a.detail),
                  _tag(_role(a.type)),
                  a.status == 'pending'
                      ? _pending(a.status)
                      : Chip2(
                          a.status.toUpperCase(),
                          bg: a.status == 'approved' ? BColors.okBg : const Color(0xFFFEE2E2),
                          fg: a.status == 'approved' ? BColors.okText : const Color(0xFF991B1B),
                          size: 10,
                          radius: 6,
                        ),
                  Text(a.submitted, style: ts(13, color: BColors.s600)),
                  a.status == 'pending' ? _btn('Review', () => _review(context, a, () => setState(() {}))) : const SizedBox(),
                ],
            ],
          ),
        ],
        title: 'Partner Applications',
        sub: 'Review and manage all incoming partner role applications',
      ),
    );
  }
}

/// React AdminUsersPage (with KYC review).
class AdminUsersPage extends StatefulWidget {
  const AdminUsersPage({super.key});
  @override
  State<AdminUsersPage> createState() => _AdminUsersPageState();
}

class _AdminUsersPageState extends State<AdminUsersPage> {
  @override
  Widget build(BuildContext context) => AdminShell(
    active: 'Users',
    title: 'Users',
    child: _page(
      [
        _Table(
          const ['User', 'Role', 'ID type', 'KYC', 'Submitted', ''],
          const [3, 2, 2, 2, 2, 2],
          [
            for (final k in kycQueue)
              [
                _two(k.name, '${k.name.split(' ').first.toLowerCase()}@example.com'),
                _tag(k.role == 'delivery_rider' ? 'Delivery Rider' : 'Customer'),
                Text(k.idType, style: ts(12, color: BColors.s600)),
                k.status == 'pending'
                    ? _pending('pending')
                    : Chip2(k.status.toUpperCase(), bg: k.status == 'approved' ? BColors.okBg : const Color(0xFFFEE2E2), fg: k.status == 'approved' ? BColors.okText : const Color(0xFF991B1B), size: 10, radius: 6),
                Text(k.submitted, style: ts(12, color: BColors.s600)),
                k.status == 'pending'
                    ? Row(
                        children: [
                          _btn('Approve', () => setState(() => k.status = 'approved')),
                          const SizedBox(width: 6),
                          _btn('Reject', () => setState(() => k.status = 'rejected'), dark: false),
                        ],
                      )
                    : const SizedBox(),
              ],
          ],
        ),
      ],
      title: 'User Management',
      sub: '1,284 users · ${kycQueue.where((k) => k.status == 'pending').length} KYC to review',
    ),
  );
}

/// React AdminLiveOrdersPage + the agreed live hex map with off-route alerts.
class AdminLiveOrdersPage extends StatefulWidget {
  const AdminLiveOrdersPage({super.key});
  @override
  State<AdminLiveOrdersPage> createState() => _AdminLiveOrdersPageState();
}

class _AdminLiveOrdersPageState extends State<AdminLiveOrdersPage> {
  int f = 0;
  @override
  Widget build(BuildContext context) {
    final active = liveOrders.where((o) => o.status != OrderStatus.delivered && o.status != OrderStatus.cancelled).toList();
    final late = active.where((o) => o.late).toList();
    final offRoute = active.where((o) => o.rider == 'Jun P.').toList();
    final list = switch (f) {
      1 => active.where((o) => o.rider == null && o.status == OrderStatus.ready).toList(),
      2 => offRoute,
      3 => late,
      _ => active,
    };
    final onWay = active.where((o) => o.status == OrderStatus.pickedUp).toList();
    return AdminShell(
      active: 'Live Orders',
      title: 'Live Orders',
      child: _page(
        [
          _wrapRow([
            _miniStat(FA.list, BColors.blue, '${active.length}', 'Active Orders'),
            _miniStat(FA.triangleExclamation, const Color(0xFFDC2626), '${late.length}', 'SLA Breached'),
            _miniStat(FA.solidClock, BColors.orange, '${offRoute.length}', 'Off Route'),
            _miniStat(FA.solidCircleCheck, const Color(0xFF16A34A), '${active.length - late.length}', 'On Track'),
            _miniStat(FA.motorcycle, BColors.purple, '${active.where((o) => o.rider == null && o.status == OrderStatus.ready).length}', 'Stuck (No Rider)'),
          ], min: 170),
          const SizedBox(height: 18),
          Box(
            radius: 16,
            border: BColors.s200,
            shadow: const [],
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                  child: Row(
                    children: [
                      Expanded(child: _two('Live Map', 'Confirmed routes as hex corridors. Red hexes = rider left the corridor.')),
                      Text('Hex = H3 res 9', style: ts(11, w: w7, color: BColors.s500)),
                    ],
                  ),
                ),
                SizedBox(
                  height: 320,
                  child: ByaheMap(
                    fit: [for (final o in active) ...o.route.points],
                    routes: [for (final o in onWay) o.route],
                    hexes: [
                      for (final o in onWay)
                        HexLayerData(hexGrid.cellsAlong(o.route.points), BColors.green.withValues(alpha: 0.12), BColors.green.withValues(alpha: 0.45)),
                      for (final o in offRoute)
                        HexLayerData(
                          [for (final h in hexGrid.cellsAlong(o.route.points).take(3)) Hex(h.q, h.r + 3)],
                          BColors.danger.withValues(alpha: 0.3),
                          BColors.danger,
                        ),
                    ],
                    pins: [
                      for (final o in active) MapPin(o.restaurant.location, Icons.storefront, BColors.orangeDeep),
                      for (final o in onWay) MapPin(pointAlong(o.route.points, o.rider == 'Jun P.' ? 0.3 : 0.6), Icons.two_wheeler, o.rider == 'Jun P.' ? BColors.danger : BColors.s900),
                    ],
                  ),
                ),
                if (offRoute.isNotEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    color: const Color(0xFFFEF2F2),
                    child: Row(
                      children: [
                        fa(FA.triangleExclamation, size: 13, color: const Color(0xFFDC2626)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${offRoute.first.code}: rider ${offRoute.first.rider} is 3 hexes off the confirmed route.',
                            style: ts(12, w: w7, color: const Color(0xFF991B1B)),
                          ),
                        ),
                        _btn('Call rider', () => snack(context, 'Calls ${offRoute.first.rider}'), dark: false),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          ChipRow(const ['All Active', 'Stuck', 'Off Route', 'Breached'], f, (i) => setState(() => f = i), padding: EdgeInsets.zero),
          const SizedBox(height: 14),
          _Table(
            const ['Health', 'Order ID', 'Restaurant', 'Status', 'Route', 'Rider', 'Created'],
            const [1, 2, 3, 2, 2, 2, 1],
            [
              for (final o in list)
                [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: o.late ? const Color(0xFFDC2626) : (offRoute.contains(o) ? BColors.orange : const Color(0xFF16A34A)),
                    ),
                  ),
                  Text('#${o.code}', style: ts(12, w: w7, color: BColors.s600)),
                  Text(o.restaurant.name, style: ts(13, w: w8)),
                  _statusChip(o.status),
                  Text('${o.route.km.toStringAsFixed(1)} km', style: ts(12, color: BColors.s600)),
                  Text(o.rider ?? '—', style: ts(12, color: BColors.s600)),
                  Text('${o.ageMin}m ago', style: ts(12, color: BColors.s500)),
                ],
            ],
          ),
        ],
        title: 'Live Orders',
        sub: '${active.length} active orders · refreshes every 15s',
        action: _btn('Refresh', () => setState(() {}), dark: false),
      ),
    );
  }

  Widget _statusChip(OrderStatus s) {
    final c = switch (s) {
      OrderStatus.pending => (BColors.orangeText, const Color(0xFFFFF7ED)),
      OrderStatus.preparing => (const Color(0xFFB45309), const Color(0xFFFFFBEB)),
      OrderStatus.ready => (BColors.purple, const Color(0xFFF5F3FF)),
      OrderStatus.pickedUp => (BColors.green, BColors.mint),
      _ => (BColors.s600, BColors.s100),
    };
    return Chip2(s.label, bg: c.$2, fg: c.$1, size: 10, radius: 6);
  }
}

/// React AdminRidersPage.
class AdminRidersPage extends StatefulWidget {
  const AdminRidersPage({super.key});
  @override
  State<AdminRidersPage> createState() => _AdminRidersPageState();
}

class _AdminRidersPageState extends State<AdminRidersPage> {
  int f = 0;
  @override
  Widget build(BuildContext context) {
    String st(Rider r) => r.status == 'delivering' ? 'busy' : r.status;
    final keys = ['all', 'online', 'busy', 'offline'];
    final list = riders.where((r) => f == 0 || st(r) == keys[f]).toList();
    Color sc(String s) => switch (s) {
      'busy' => BColors.orange,
      'online' => const Color(0xFF16A34A),
      _ => BColors.s400,
    };
    return AdminShell(
      active: 'Riders',
      title: 'Riders',
      child: _page(
        [
          _wrapRow([
            _miniStat(FA.users, BColors.blue, '${riders.length}', 'Total Riders'),
            _miniStat(FA.solidCircleDot, const Color(0xFF16A34A), '${riders.where((r) => st(r) == 'online').length}', 'Online'),
            _miniStat(FA.truckFast, BColors.orange, '${riders.where((r) => st(r) == 'busy').length}', 'Busy'),
            _miniStat(FA.solidMoon, BColors.s400, '${riders.where((r) => st(r) == 'offline').length}', 'Offline'),
          ]),
          const SizedBox(height: 18),
          ChipRow(const ['All', 'Online', 'Busy', 'Offline'], f, (i) => setState(() => f = i), padding: EdgeInsets.zero),
          const SizedBox(height: 14),
          _Table(
            const ['Rider', 'Status', 'Plate', 'Today', 'Last seen', 'Actions'],
            const [3, 2, 2, 2, 2, 2],
            [
              for (final r in list)
                [
                  Row(
                    children: [
                      Initials(r.name[0], size: 34, color: BColors.orange),
                      const SizedBox(width: 10),
                      _two(r.name, r.city),
                    ],
                  ),
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(color: sc(st(r)), shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                      Text(st(r)[0].toUpperCase() + st(r).substring(1), style: ts(12, w: w7, color: sc(st(r)))),
                    ],
                  ),
                  Text(r.plate, style: ts(12, color: BColors.s600)),
                  Text('${r.today} deliveries', style: ts(12, color: BColors.s600)),
                  Text('1m ago', style: ts(12, color: BColors.s500)),
                  _btn('Assign Order', () => snack(context, 'Pick an order for ${r.name}'), dark: false),
                ],
            ],
          ),
        ],
        title: 'Rider Management',
        sub: '${riders.length} riders registered',
      ),
    );
  }
}

class AdminPermissionsPage extends StatelessWidget {
  const AdminPermissionsPage({super.key});
  @override
  Widget build(BuildContext context) {
    const perms = ['users.view', 'kyc.review', 'applications.review', 'orders.live', 'riders.assign'];
    const roles = {
      'super_admin': [1, 1, 1, 1, 1],
      'admin_manager': [1, 1, 0, 1, 1],
      'admin_executive': [1, 0, 0, 1, 0],
    };
    return AdminShell(
      active: 'Permissions',
      title: 'Permissions',
      child: _page(
        [
          _Table(
            ['Permission', ...roles.keys],
            const [3, 2, 2, 2],
            [
              for (var i = 0; i < perms.length; i++)
                [
                  Text(perms[i], style: ts(13, w: w7)),
                  for (final r in roles.values) fa(r[i] == 1 ? FA.solidCircleCheck : FA.circle, size: 14, color: r[i] == 1 ? BColors.green : BColors.s300),
                ],
            ],
          ),
        ],
        title: 'Role Permissions',
        sub: 'Which admin role can do what',
      ),
    );
  }
}

class AdminAuditPage extends StatelessWidget {
  const AdminAuditPage({super.key});
  @override
  Widget build(BuildContext context) => AdminShell(
    active: 'Audit Log',
    title: 'Audit Log',
    child: _page(
      [
        _Table(
          const ['When', 'Who', 'Action', 'Target'],
          const [2, 2, 3, 3],
          [
            for (final e in const [
              ('2m ago', 'Admin Dela Cruz', 'kyc.approve', 'Jose Reyes'),
              ('14m ago', 'System', 'order.sla_breach', 'BYH-24078'),
              ('1h ago', 'Admin Dela Cruz', 'application.approve', 'Carlo Bautista (rider)'),
              ('3h ago', 'Ops Manager', 'rider.assign', 'BYH-24070 → Jun P.'),
            ])
              [
                Text(e.$1, style: ts(12, color: BColors.s500)),
                Text(e.$2, style: ts(13, w: w7)),
                Text(e.$3, style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: BColors.s700)),
                Text(e.$4, style: ts(12, color: BColors.s600)),
              ],
          ],
        ),
      ],
      title: 'Audit Log',
      sub: 'Every admin action is saved',
    ),
  );
}

class _Later extends StatelessWidget {
  final String title, body;
  const _Later(this.title, this.body);
  @override
  Widget build(BuildContext context) => AdminShell(
    active: title,
    title: title,
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const IconTile(FA.screwdriverWrench, size: 64, iconSize: 24, radius: 18),
          const SizedBox(height: 14),
          Text(title, style: ts(18, w: w9)),
          const SizedBox(height: 6),
          Text(body, style: ts(13, color: BColors.s500)),
          const SizedBox(height: 10),
          const Chip2('NOT IN THIS PROTOTYPE', bg: BColors.cream, fg: BColors.orangeText, size: 10),
        ],
      ),
    ),
  );
}
