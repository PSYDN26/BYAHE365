import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/mock.dart';
import '../geo/geo.dart';
import '../widgets/chat.dart';
import '../widgets/map_view.dart';
import '../widgets/photo_upload.dart';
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
      _Item(
        FA.fileCircleCheck,
        'Applications',
        () => const AdminApplicationsPage(),
      ),
      _Item(FA.users, 'Users', () => const AdminUsersPage()),
      _Item(FA.scroll, 'Audit Log', () => const AdminAuditPage()),
      _Item(FA.shieldHalved, 'Permissions', () => const AdminPermissionsPage()),
    ],
  ),
  (
    'Content',
    [_Item(FA.houseUser, 'Homepage', () => const AdminHomepagePage())],
  ),
  (
    'Merchants',
    [
      _Item(
        FA.tags,
        'Store Categories',
        () => const AdminStoreCategoriesPage(),
      ),
      _Item(FA.qrcode, 'Deposit QR', () => const AdminDepositQrPage()),
    ],
  ),
  (
    'Delivery Ops',
    [
      _Item(
        FA.solidCircleDot,
        'Live Orders',
        () => const AdminLiveOrdersPage(),
        ops: true,
      ),
      _Item(
        FA.personBiking,
        'Riders',
        () => const AdminRidersPage(),
        ops: true,
      ),
      _Item(
        FA.solidFlag,
        'Chat Reports',
        () => const AdminReportsPage(),
        ops: true,
      ),
      _Item(
        FA.ticket,
        'Support Tickets',
        () => const AdminTicketsPage(),
        ops: true,
      ),
    ],
  ),
];

/// React AdminShell: dark sidebar with groups, white top bar with title + date.
class AdminShell extends StatelessWidget {
  final String active, title;
  final Widget child;
  final VoidCallback? onExit;
  const AdminShell({
    super.key,
    required this.active,
    required this.title,
    required this.child,
    this.onExit,
  });

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.of(context).size.width < 900;
    final side = _side(context, narrow);
    return Scaffold(
      backgroundColor: BColors.s50,
      drawer: narrow
          ? Drawer(backgroundColor: _sidebar, width: 240, child: side)
          : null,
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
                          builder: (c) => IconButton(
                            onPressed: () => Scaffold.of(c).openDrawer(),
                            icon: fa(FA.bars, size: 16, color: BColors.s700),
                          ),
                        ),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: ts(15, w: w8)),
                            Text(
                              'BYAHE-A0001',
                              style: ts(11, color: BColors.s400),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: BColors.s100,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: BColors.s200),
                        ),
                        child: Text(
                          'Dec 17, 2026',
                          style: ts(11, w: w7, color: BColors.s600),
                        ),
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
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: Color(0x14FFFFFF))),
          ),
          child: Row(
            children: [
              const LogoMark(30, white: true),
              const SizedBox(width: 10),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (tealPalette)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 3),
                      child: BrandWord(16),
                    )
                  else
                    Text.rich(
                      const TextSpan(
                        text: 'Byahe',
                        children: [
                          TextSpan(
                            text: '365',
                            style: TextStyle(color: BColors.orange),
                          ),
                        ],
                      ),
                      style: ts(16, w: w9, color: Colors.white),
                    ),
                  Text(
                    'ADMIN PANEL',
                    style: ts(
                      9,
                      w: w8,
                      color: const Color(0x66FFFFFF),
                      ls: 1.2,
                    ),
                  ),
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
                  child: Text(
                    g.$1.toUpperCase(),
                    style: ts(
                      9,
                      w: w8,
                      color: const Color(0x59FFFFFF),
                      ls: 1.4,
                    ),
                  ),
                ),
                for (final it in g.$2) _item(context, it),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Divider(height: 1, color: Color(0x14FFFFFF)),
                ),
              ],
              if (onExit != null)
                ListTile(
                  dense: true,
                  onTap: onExit,
                  leading: fa(
                    FA.arrowLeft,
                    size: 12,
                    color: const Color(0x66FFFFFF),
                  ),
                  title: Text(
                    'Back to App',
                    style: ts(12, color: const Color(0x66FFFFFF)),
                  ),
                ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: Color(0x14FFFFFF))),
          ),
          child: Row(
            children: [
              const Initials('AD', size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Admin Dela Cruz',
                      style: ts(12, w: w8, color: Colors.white),
                    ),
                    Text(
                      'Super Admin',
                      style: ts(10, w: w7, color: BColors.orange),
                    ),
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
    final bg = on
        ? (it.ops
              ? BColors.orange.withValues(alpha: 0.18)
              : BColors.green.withValues(alpha: 0.8))
        : Colors.transparent;
    final ic = on
        ? (it.ops ? BColors.orange : Colors.white)
        : const Color(0x66FFFFFF);
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () {
            if (Scaffold.maybeOf(context)?.isDrawerOpen ?? false)
              Navigator.pop(context);
            Navigator.of(context)
                .pushAndRemoveUntil(instant(it.page()), (r) => false);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                SizedBox(width: 22, child: fa(it.icon, size: 14, color: ic)),
                const SizedBox(width: 10),
                Text(
                  it.label,
                  style: ts(
                    13,
                    w: on ? w8 : w5,
                    color: on
                        ? (it.ops ? BColors.orange : Colors.white)
                        : const Color(0x99FFFFFF),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Widget _page(
  List<Widget> children, {
  String? title,
  String? sub,
  Widget? action,
}) => ListView(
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
                if (sub != null) ...[
                  const SizedBox(height: 4),
                  Text(sub, style: ts(13, color: BColors.s500)),
                ],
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

Widget _statCard(
  FaIconData icon,
  Color c,
  String v,
  String l, {
  String? note,
}) => Box(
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
      Text(
        l,
        style: ts(12, w: w7, color: BColors.s500),
      ),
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
    return Wrap(
      spacing: 16,
      runSpacing: 16,
      children: [for (final i in items) SizedBox(width: w, child: i)],
    );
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
                  child: Text(
                    cols[i].toUpperCase(),
                    style: ts(10, w: w8, color: BColors.s400, ls: 0.8),
                  ),
                ),
            ],
          ),
        ),
        for (var r = 0; r < rows.length; r++)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: r == rows.length - 1
                      ? Colors.transparent
                      : BColors.s100,
                ),
              ),
            ),
            child: Row(
              children: [
                for (var i = 0; i < rows[r].length; i++)
                  Expanded(
                    flex: flex[i],
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: rows[r][i],
                    ),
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

Widget _tag(String t) =>
    Chip2(t, bg: BColors.s100, fg: BColors.s700, radius: 6);
Widget _pending(String t) => Chip2(
  t.toUpperCase(),
  bg: const Color(0xFFFEF3C7),
  fg: const Color(0xFF92400E),
  size: 10,
  radius: 6,
);

Widget _btn(String t, VoidCallback onTap, {bool dark = true}) =>
    GestureDetector(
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
          child: Text(
            t,
            style: ts(12, w: w8, color: dark ? Colors.white : BColors.green),
          ),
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
          _statCard(
            FA.solidClock,
            BColors.orange,
            '${applications.where((a) => a.status == 'pending').length}',
            'Pending Applications',
          ),
          _statCard(FA.solidHandshake, BColors.green, '42', 'Active Partners'),
          _statCard(
            FA.solidCalendar,
            BColors.purple,
            '7',
            'Applications This Week',
            note: '7 days',
          ),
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
                _btn(
                  'Review',
                  () => _review(context, a, () => setState(() {})),
                ),
              ],
          ],
          header: Padding(
            padding: const EdgeInsets.all(22),
            child: Row(
              children: [
                Expanded(
                  child: _two(
                    'Recent Applications',
                    'Latest partner applications across all roles',
                  ),
                ),
                _btn(
                  'View all',
                  () => Navigator.of(context).pushAndRemoveUntil(
                    instant(const AdminApplicationsPage()),
                    (r) => false,
                  ),
                  dark: false,
                ),
              ],
            ),
          ),
        ),
      ]),
    ),
  );
}

Future<void> _review(
  BuildContext context,
  Application a,
  VoidCallback done,
) async {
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
                for (final d in [
                  'ID photo',
                  'Selfie',
                  a.type == 'Merchant' ? 'Business permit' : "Driver's license",
                ])
                  Expanded(
                    child: Container(
                      height: 80,
                      margin: const EdgeInsets.only(right: 8),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: BColors.s100,
                        borderRadius: BorderRadius.circular(10),
                      ),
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
          child: Text(
            'Reject',
            style: ts(13, w: w8, color: const Color(0xFFDC2626)),
          ),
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
    final list = applications
        .where((a) => tab == 0 || a.status == tabs[tab].toLowerCase())
        .toList();
    return AdminShell(
      active: 'Applications',
      title: 'Applications',
      child: _page(
        [
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: BColors.s100,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < tabs.length; i++)
                    GestureDetector(
                      onTap: () => setState(() => tab = i),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: i == tab ? Colors.white : Colors.transparent,
                          borderRadius: BorderRadius.circular(9),
                          boxShadow: i == tab
                              ? const [
                                  BoxShadow(
                                    color: Color(0x14000000),
                                    blurRadius: 4,
                                  ),
                                ]
                              : null,
                        ),
                        child: Text(
                          tabs[i],
                          style: ts(
                            12,
                            w: w8,
                            color: i == tab ? BColors.s900 : BColors.s400,
                          ),
                        ),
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
                          bg: a.status == 'approved'
                              ? BColors.okBg
                              : const Color(0xFFFEE2E2),
                          fg: a.status == 'approved'
                              ? BColors.okText
                              : const Color(0xFF991B1B),
                          size: 10,
                          radius: 6,
                        ),
                  Text(a.submitted, style: ts(13, color: BColors.s600)),
                  a.status == 'pending'
                      ? _btn(
                          'Review',
                          () => _review(context, a, () => setState(() {})),
                        )
                      : const SizedBox(),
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
                _two(
                  k.name,
                  '${k.name.split(' ').first.toLowerCase()}@example.com',
                ),
                _tag(
                  k.role == 'delivery_rider' ? 'Delivery Rider' : 'Customer',
                ),
                Text(k.idType, style: ts(12, color: BColors.s600)),
                k.status == 'pending'
                    ? _pending('pending')
                    : Chip2(
                        k.status.toUpperCase(),
                        bg: k.status == 'approved'
                            ? BColors.okBg
                            : const Color(0xFFFEE2E2),
                        fg: k.status == 'approved'
                            ? BColors.okText
                            : const Color(0xFF991B1B),
                        size: 10,
                        radius: 6,
                      ),
                Text(k.submitted, style: ts(12, color: BColors.s600)),
                k.status == 'pending'
                    ? Row(
                        children: [
                          _btn(
                            'Approve',
                            () => setState(() => k.status = 'approved'),
                          ),
                          const SizedBox(width: 6),
                          _btn(
                            'Reject',
                            () => setState(() => k.status = 'rejected'),
                            dark: false,
                          ),
                        ],
                      )
                    : const SizedBox(),
              ],
          ],
        ),
      ],
      title: 'User Management',
      sub:
          '1,284 users · ${kycQueue.where((k) => k.status == 'pending').length} KYC to review',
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
    final active = liveOrders
        .where(
          (o) =>
              o.status != OrderStatus.delivered &&
              o.status != OrderStatus.cancelled,
        )
        .toList();
    final late = active.where((o) => o.late).toList();
    final offRoute = active.where((o) => o.rider == 'Jun P.').toList();
    final list = switch (f) {
      1 =>
        active
            .where((o) => o.rider == null && o.status == OrderStatus.ready)
            .toList(),
      2 => offRoute,
      3 => late,
      _ => active,
    };
    final onWay = active
        .where((o) => o.status == OrderStatus.pickedUp)
        .toList();
    return AdminShell(
      active: 'Live Orders',
      title: 'Live Orders',
      child: _page(
        [
          _wrapRow([
            _miniStat(
              FA.list,
              BColors.blue,
              '${active.length}',
              'Active Orders',
            ),
            _miniStat(
              FA.triangleExclamation,
              const Color(0xFFDC2626),
              '${late.length}',
              'SLA Breached',
            ),
            _miniStat(
              FA.solidClock,
              BColors.orange,
              '${offRoute.length}',
              'Off Route',
            ),
            _miniStat(
              FA.solidCircleCheck,
              const Color(0xFF16A34A),
              '${active.length - late.length}',
              'On Track',
            ),
            _miniStat(
              FA.motorcycle,
              BColors.purple,
              '${active.where((o) => o.rider == null && o.status == OrderStatus.ready).length}',
              'Stuck (No Rider)',
            ),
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
                      Expanded(
                        child: _two(
                          'Live Map',
                          'Confirmed routes as hex corridors. Red hexes = rider left the corridor.',
                        ),
                      ),
                      Text(
                        'Hex = H3 res 9',
                        style: ts(11, w: w7, color: BColors.s500),
                      ),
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
                        HexLayerData(
                          hexGrid.cellsAlong(o.route.points),
                          BColors.green.withValues(alpha: 0.12),
                          BColors.green.withValues(alpha: 0.45),
                        ),
                      for (final o in offRoute)
                        HexLayerData(
                          [
                            for (final h
                                in hexGrid.cellsAlong(o.route.points).take(3))
                              Hex(h.q, h.r + 3),
                          ],
                          BColors.danger.withValues(alpha: 0.3),
                          BColors.danger,
                        ),
                    ],
                    pins: [
                      for (final o in active)
                        MapPin(
                          o.restaurant.location,
                          Icons.storefront,
                          BColors.orangeDeep,
                        ),
                      for (final o in onWay)
                        MapPin(
                          pointAlong(
                            o.route.points,
                            o.rider == 'Jun P.' ? 0.3 : 0.6,
                          ),
                          Icons.two_wheeler,
                          o.rider == 'Jun P.' ? BColors.danger : BColors.s900,
                        ),
                    ],
                  ),
                ),
                if (offRoute.isNotEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    color: const Color(0xFFFEF2F2),
                    child: Row(
                      children: [
                        fa(
                          FA.triangleExclamation,
                          size: 13,
                          color: const Color(0xFFDC2626),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${offRoute.first.code}: rider ${offRoute.first.rider} is 3 hexes off the confirmed route.',
                            style: ts(
                              12,
                              w: w7,
                              color: const Color(0xFF991B1B),
                            ),
                          ),
                        ),
                        _btn(
                          'Call rider',
                          () => snack(context, 'Calls ${offRoute.first.rider}'),
                          dark: false,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          ChipRow(
            const ['All Active', 'Stuck', 'Off Route', 'Breached'],
            f,
            (i) => setState(() => f = i),
            padding: EdgeInsets.zero,
          ),
          const SizedBox(height: 14),
          _Table(
            const [
              'Health',
              'Order ID',
              'Restaurant',
              'Status',
              'Route',
              'Rider',
              'Created',
            ],
            const [1, 2, 3, 2, 2, 2, 1],
            [
              for (final o in list)
                [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: o.late
                          ? const Color(0xFFDC2626)
                          : (offRoute.contains(o)
                                ? BColors.orange
                                : const Color(0xFF16A34A)),
                    ),
                  ),
                  Text(
                    '#${o.code}',
                    style: ts(12, w: w7, color: BColors.s600),
                  ),
                  Text(o.title, style: ts(13, w: w8)),
                  _statusChip(o.status),
                  Text(
                    '${o.route.km.toStringAsFixed(1)} km',
                    style: ts(12, color: BColors.s600),
                  ),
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
      OrderStatus.preparing => (
        const Color(0xFFB45309),
        const Color(0xFFFFFBEB),
      ),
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
            _miniStat(
              FA.users,
              BColors.blue,
              '${riders.length}',
              'Total Riders',
            ),
            _miniStat(
              FA.solidCircleDot,
              const Color(0xFF16A34A),
              '${riders.where((r) => st(r) == 'online').length}',
              'Online',
            ),
            _miniStat(
              FA.truckFast,
              BColors.orange,
              '${riders.where((r) => st(r) == 'busy').length}',
              'Busy',
            ),
            _miniStat(
              FA.solidMoon,
              BColors.s400,
              '${riders.where((r) => st(r) == 'offline').length}',
              'Offline',
            ),
          ]),
          const SizedBox(height: 18),
          ChipRow(
            const ['All', 'Online', 'Busy', 'Offline'],
            f,
            (i) => setState(() => f = i),
            padding: EdgeInsets.zero,
          ),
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
                        decoration: BoxDecoration(
                          color: sc(st(r)),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        st(r)[0].toUpperCase() + st(r).substring(1),
                        style: ts(12, w: w7, color: sc(st(r))),
                      ),
                    ],
                  ),
                  Text(r.plate, style: ts(12, color: BColors.s600)),
                  Text(
                    '${r.today} deliveries',
                    style: ts(12, color: BColors.s600),
                  ),
                  Text('1m ago', style: ts(12, color: BColors.s500)),
                  _btn(
                    'Assign Order',
                    () => snack(context, 'Pick an order for ${r.name}'),
                    dark: false,
                  ),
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
    const perms = [
      'users.view',
      'kyc.review',
      'applications.review',
      'orders.live',
      'riders.assign',
    ];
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
          _Table(['Permission', ...roles.keys], const [3, 2, 2, 2], [
            for (var i = 0; i < perms.length; i++)
              [
                Text(perms[i], style: ts(13, w: w7)),
                for (final r in roles.values)
                  fa(
                    r[i] == 1 ? FA.solidCircleCheck : FA.circle,
                    size: 14,
                    color: r[i] == 1 ? BColors.green : BColors.s300,
                  ),
              ],
          ]),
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
        _Table(const ['When', 'Who', 'Action', 'Target'], const [2, 2, 3, 3], [
          for (final e in const [
            ('2m ago', 'Admin Dela Cruz', 'kyc.approve', 'Jose Reyes'),
            ('14m ago', 'System', 'order.sla_breach', 'BYH-24078'),
            (
              '1h ago',
              'Admin Dela Cruz',
              'application.approve',
              'Carlo Bautista (rider)',
            ),
            ('3h ago', 'Ops Manager', 'rider.assign', 'BYH-24070 → Jun P.'),
          ])
            [
              Text(e.$1, style: ts(12, color: BColors.s500)),
              Text(e.$2, style: ts(13, w: w7)),
              Text(
                e.$3,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  color: BColors.s700,
                ),
              ),
              Text(e.$4, style: ts(12, color: BColors.s600)),
            ],
        ]),
      ],
      title: 'Audit Log',
      sub: 'Every admin action is saved',
    ),
  );
}

/// Photos bundled in the prototype. The real app uploads to storage.
const _photoLibrary = [
  ('assets/photos/hero_beach.jpg', 'Calapan beaches'),
  ('assets/photos/hero_mountain.jpg', 'Mt. Halcon view'),
  ('assets/photos/hero_food.jpg', 'Local food'),
  ('assets/photos/promo_food.jpg', 'Food spread'),
  ('assets/photos/food_lutong.jpg', 'Lutong bahay'),
  ('assets/photos/food_inasal.jpg', 'Grilled chicken'),
];

const _serviceNames = {
  'food': 'Food',
  'express': 'Express',
  'pasalubong': 'Pasalubong',
};

/// Admin: manage the customer Home (hero photos, deals, featured food).
/// Featured food is MANUAL (admin picks) or AUTOMATIC (score, see HomeContent.ranked).
class AdminHomepagePage extends StatefulWidget {
  const AdminHomepagePage({super.key});
  @override
  State<AdminHomepagePage> createState() => _AdminHomepagePageState();
}

class _AdminHomepagePageState extends State<AdminHomepagePage> {
  HomeContent get hc => homeContent;
  void _save(VoidCallback f) {
    setState(f);
    hc.changed();
  }

  @override
  Widget build(BuildContext context) => AdminShell(
    active: 'Homepage',
    title: 'Homepage',
    child: _page(
      [
        _section(
          FA.images,
          'Hero photos',
          'Big photos at the top of the customer Home. They change every 4.5 s, in this order.',
          action: _btn('+ Add photo', () => _pickPhoto(null)),
          child: Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [for (var i = 0; i < hc.heroes.length; i++) _heroCard(i)],
          ),
        ),
        const SizedBox(height: 20),
        _section(
          FA.tags,
          'Featured deals',
          'Banners in "Deals & Promos". Each banner opens its service. Only Food, Express and Pasalubong.',
          action: _btn('+ Add deal', () => _editDeal(null)),
          child: Column(children: [for (final d in hc.deals) _dealRow(d)]),
        ),
        const SizedBox(height: 20),
        _section(
          FA.rankingStar,
          'Featured food',
          'Restaurants in the Home food row.',
          action: _modeSwitch(),
          child: hc.mode == FeaturedMode.auto ? _auto() : _manual(),
        ),
      ],
      title: 'Customer Homepage',
      sub: 'Changes show on the customer Home at once. Open Customer from "All prototypes" to see them.',
    ),
  );

  Widget _section(
    FaIconData icon,
    String title,
    String sub, {
    Widget? action,
    required Widget child,
  }) => Box(
    radius: 16,
    border: BColors.s200,
    shadow: const [],
    padding: const EdgeInsets.all(22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconTile(icon, size: 36, iconSize: 14, radius: 10),
            const SizedBox(width: 12),
            Expanded(child: _two(title, sub)),
            ?action,
          ],
        ),
        const SizedBox(height: 18),
        child,
      ],
    ),
  );

  // ---- Hero photos
  Widget _heroCard(int i) {
    final h = hc.heroes[i];
    return Container(
      width: 230,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: BColors.s200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              Opacity(
                opacity: h.on ? 1 : 0.35,
                child: heroImage(h, height: 120, width: 230),
              ),
              Positioned(
                top: 8,
                left: 8,
                child: Chip2(
                  '#${i + 1}',
                  bg: const Color(0xCC0F172A),
                  fg: Colors.white,
                  size: 10,
                  radius: 6,
                ),
              ),
              if (!h.on)
                const Positioned(
                  top: 8,
                  right: 8,
                  child: Chip2(
                    'HIDDEN',
                    bg: BColors.s100,
                    fg: BColors.s600,
                    size: 10,
                    radius: 6,
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        h.label,
                        style: ts(13, w: w8),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Toggle(h.on, (v) => _save(() => h.on = v), w: 38, h: 22),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _iconBtn(
                      FA.arrowLeft,
                      i == 0
                          ? null
                          : () => _save(
                              () => hc.heroes.insert(
                                i - 1,
                                hc.heroes.removeAt(i),
                              ),
                            ),
                    ),
                    _iconBtn(
                      FA.arrowRight,
                      i == hc.heroes.length - 1
                          ? null
                          : () => _save(
                              () => hc.heroes.insert(
                                i + 1,
                                hc.heroes.removeAt(i),
                              ),
                            ),
                    ),
                    const Spacer(),
                    _iconBtn(FA.solidImage, () => _pickPhoto(i)),
                    _iconBtn(
                      FA.solidTrashCan,
                      hc.heroes.length <= 1
                          ? null
                          : () => _save(() => hc.heroes.removeAt(i)),
                      danger: true,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _iconBtn(
    FaIconData icon,
    VoidCallback? onTap, {
    bool danger = false,
  }) => Padding(
    padding: const EdgeInsets.only(right: 6),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 30,
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: BColors.s50,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: BColors.s200),
        ),
        child: fa(
          icon,
          size: 12,
          color: onTap == null
              ? BColors.s300
              : (danger ? BColors.red : BColors.s600),
        ),
      ),
    ),
  );

  Future<void> _pickPhoto(int? replace) async {
    final pick = await showDialog<(String, String, WebpPhoto?)>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        title: Text(
          replace == null ? 'Add hero photo' : 'Replace photo',
          style: ts(16, w: w9),
        ),
        content: SizedBox(
          width: 520,
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final p in _photoLibrary)
                InkWell(
                  onTap: () => Navigator.pop(c, (p.$1, p.$2, null)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.asset(
                          p.$1,
                          width: 160,
                          height: 90,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(p.$2, style: ts(12, w: w7)),
                    ],
                  ),
                ),
              InkWell(
                onTap: () async {
                  final p = await pickWebp(PhotoUse.hero);
                  if (p != null && c.mounted) Navigator.pop(c, ('', p.name, p));
                },
                child: Container(
                  width: 160,
                  height: 90,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: BColors.mint,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: BColors.green),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      fa(FA.cloudArrowUp, size: 18, color: BColors.green),
                      const SizedBox(height: 4),
                      Text(
                        'Upload photo',
                        style: ts(12, w: w8, color: BColors.green),
                      ),
                      Text('Saved as WebP', style: ts(10, color: BColors.s500)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (pick == null) return;
    final label = pick.$3 == null ? pick.$2 : 'Uploaded photo';
    _save(() {
      final slide = HeroSlide(
        pick.$1,
        label,
        on: replace == null ? true : hc.heroes[replace].on,
        bytes: pick.$3?.bytes,
      );
      if (replace == null) {
        hc.heroes.add(slide);
      } else {
        hc.heroes[replace] = slide;
      }
    });
    if (pick.$3 != null && mounted)
      snack(context, 'Hero photo saved as WebP: ${pick.$3!.sizeText}');
  }

  // ---- Deals
  Widget _dealRow(Deal d) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: BColors.s50,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: BColors.s200),
    ),
    child: Row(
      children: [
        Opacity(
          opacity: d.on ? 1 : 0.4,
          child: Container(
            width: 150,
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: d.colors),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  d.tag,
                  style: ts(8, w: w9, color: const Color(0xB3FFFFFF), ls: 1),
                ),
                Text(
                  d.title,
                  style: ts(11, w: w9, color: Colors.white),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(child: _two(d.title, d.sub)),
        Chip2(
          _serviceNames[d.service]!,
          bg: BColors.mint,
          fg: BColors.green,
          size: 11,
          radius: 6,
        ),
        const SizedBox(width: 14),
        Toggle(d.on, (v) => _save(() => d.on = v), w: 38, h: 22),
        const SizedBox(width: 10),
        _iconBtn(FA.solidPenToSquare, () => _editDeal(d)),
        _iconBtn(
          FA.solidTrashCan,
          () => _save(() => hc.deals.remove(d)),
          danger: true,
        ),
      ],
    ),
  );

  Future<void> _editDeal(Deal? d) async {
    final tag = TextEditingController(text: d?.tag ?? 'NEW DEAL');
    final title = TextEditingController(text: d?.title ?? '');
    final sub = TextEditingController(text: d?.sub ?? '');
    var service = d?.service ?? 'food';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          backgroundColor: Colors.white,
          title: Text(
            d == null ? 'Add deal' : 'Edit deal',
            style: ts(16, w: w9),
          ),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Field(
                  label: 'Small label',
                  hint: 'e.g. FOOD DEALS',
                  controller: tag,
                ),
                const SizedBox(height: 10),
                Field(
                  label: 'Title',
                  hint: 'e.g. Free Delivery Today',
                  controller: title,
                ),
                const SizedBox(height: 10),
                Field(
                  label: 'Details',
                  hint: 'e.g. On orders above P350',
                  controller: sub,
                ),
                const SizedBox(height: 12),
                Text(
                  'Opens',
                  style: ts(12, w: w7, color: BColors.s700),
                ),
                const SizedBox(height: 6),
                ChipRow(
                  _serviceNames.values.toList(),
                  _serviceNames.keys.toList().indexOf(service),
                  (i) => set(() => service = _serviceNames.keys.elementAt(i)),
                  padding: EdgeInsets.zero,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            _btn('Save', () => Navigator.pop(c, true)),
          ],
        ),
      ),
    );
    if (ok != true || title.text.trim().isEmpty) return;
    _save(() {
      if (d == null) {
        final colors = switch (service) {
          'express' => const [BColors.green, BColors.greenLight],
          'pasalubong' => const [BColors.greenDark, Color(0xFFB45309)],
          _ => const [Color(0xFFB45309), BColors.orange],
        };
        hc.deals.add(
          Deal(
            tag.text.trim().toUpperCase(),
            title.text.trim(),
            sub.text.trim(),
            service,
            colors,
          ),
        );
      } else {
        d
          ..tag = tag.text.trim().toUpperCase()
          ..title = title.text.trim()
          ..sub = sub.text.trim();
      }
    });
  }

  // ---- Featured food
  Widget _modeSwitch() => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: BColors.s100,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final m in FeaturedMode.values)
          GestureDetector(
            onTap: () => _save(() => hc.mode = m),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: hc.mode == m ? Colors.white : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  fa(
                    m == FeaturedMode.auto
                        ? FA.wandMagicSparkles
                        : FA.thumbtack,
                    size: 11,
                    color: hc.mode == m ? BColors.green : BColors.s500,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    m == FeaturedMode.auto ? 'Automatic' : 'Manual',
                    style: ts(
                      12,
                      w: w8,
                      color: hc.mode == m ? BColors.green : BColors.s500,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );

  Widget _auto() {
    final ranked = hc.ranked();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Each customer gets their own list. Score = weighted average of 4 factors (each 0 to 100%). Closed stores are skipped. Preview below is for Juan (Home, Brgy. Lalud).',
          style: ts(12, color: BColors.s500, h: 1.5),
        ),
        const SizedBox(height: 14),
        _wrapRow([for (final f in hc.factors) _slider(f)], min: 230),
        const SizedBox(height: 12),
        Row(
          children: [
            Text(
              'Show top',
              style: ts(12, w: w7, color: BColors.s600),
            ),
            const SizedBox(width: 8),
            for (final n in const [3, 4, 5])
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: GestureDetector(
                  onTap: () => _save(() => hc.maxFeatured = n),
                  child: Chip2(
                    '$n',
                    bg: hc.maxFeatured == n ? BColors.green : BColors.s100,
                    fg: hc.maxFeatured == n ? Colors.white : BColors.s600,
                    size: 12,
                    radius: 8,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        _Table(
          const [
            '#',
            'Restaurant',
            'Orders',
            'Recommend',
            'Distance',
            'Reviews',
            'Score',
            'Why (shown to customer)',
          ],
          const [1, 4, 2, 2, 2, 2, 2, 4],
          [
            for (var i = 0; i < ranked.length; i++)
              [
                Text(
                  '${i + 1}',
                  style: ts(
                    13,
                    w: w9,
                    color: i < hc.maxFeatured ? BColors.green : BColors.s400,
                  ),
                ),
                _two(
                  ranked[i].r.name,
                  i < hc.maxFeatured ? 'On Home' : 'Not shown',
                ),
                for (final k in const [
                  'orders',
                  'recommend',
                  'distance',
                  'reviews',
                ])
                  _bar(ranked[i].parts[k]!),
                Text(
                  '${(ranked[i].score * 100).round()}',
                  style: ts(14, w: w9, color: BColors.green),
                ),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final w in ranked[i].reasons)
                      Chip2(
                        w,
                        bg: BColors.mint,
                        fg: BColors.green,
                        size: 10,
                        radius: 6,
                      ),
                  ],
                ),
              ],
          ],
        ),
      ],
    );
  }

  Widget _slider(Factor f) {
    final total = hc.factors.fold(0.0, (a, x) => a + x.weight);
    final pct = total == 0 ? 0 : (f.weight / total * 100).round();
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
      decoration: BoxDecoration(
        color: BColors.s50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: BColors.s200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(f.label, style: ts(13, w: w8)),
              ),
              Text(
                '$pct%',
                style: ts(13, w: w9, color: BColors.green),
              ),
            ],
          ),
          Slider(
            value: f.weight,
            onChanged: (v) => _save(() => f.weight = v),
            activeColor: BColors.green,
            inactiveColor: BColors.s200,
          ),
        ],
      ),
    );
  }

  Widget _bar(double v) => Row(
    children: [
      Expanded(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: v.clamp(0, 1),
            minHeight: 6,
            color: BColors.green,
            backgroundColor: BColors.s100,
          ),
        ),
      ),
      const SizedBox(width: 6),
      SizedBox(
        width: 28,
        child: Text('${(v * 100).round()}', style: ts(11, color: BColors.s500)),
      ),
    ],
  );

  Widget _manual() {
    final food = storesOf(StoreKind.food);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Pick the restaurants to feature, in order. Every customer sees the same list.',
          style: ts(12, color: BColors.s500),
        ),
        const SizedBox(height: 12),
        for (final r in food)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: hc.manual.contains(r.id) ? BColors.mint : BColors.s50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: hc.manual.contains(r.id) ? BColors.green : BColors.s200,
              ),
            ),
            child: Row(
              children: [
                Checkbox(
                  value: hc.manual.contains(r.id),
                  activeColor: BColors.green,
                  onChanged: r.open
                      ? (v) => _save(
                          () => v == true
                              ? hc.manual.add(r.id)
                              : hc.manual.remove(r.id),
                        )
                      : null,
                ),
                if (hc.manual.contains(r.id))
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Chip2(
                      '#${hc.manual.indexOf(r.id) + 1}',
                      bg: BColors.green,
                      fg: Colors.white,
                      size: 10,
                      radius: 6,
                    ),
                  ),
                Expanded(
                  child: _two(
                    r.name,
                    '${r.cuisine} · ${r.rating} ★ (${r.reviews})${r.open ? '' : ' · CLOSED'}',
                  ),
                ),
                if (hc.manual.contains(r.id)) ...[
                  _iconBtn(
                    FA.arrowUp,
                    hc.manual.indexOf(r.id) == 0
                        ? null
                        : () => _save(() => _move(r.id, -1)),
                  ),
                  _iconBtn(
                    FA.arrowDown,
                    hc.manual.indexOf(r.id) == hc.manual.length - 1
                        ? null
                        : () => _save(() => _move(r.id, 1)),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  void _move(String id, int by) {
    final i = hc.manual.indexOf(id);
    hc.manual.insert(i + by, hc.manual.removeAt(i));
  }
}

/// Reports sent from the customer-rider chat. Admin sees the full thread.
class AdminReportsPage extends StatefulWidget {
  const AdminReportsPage({super.key});
  @override
  State<AdminReportsPage> createState() => _AdminReportsPageState();
}

class _AdminReportsPageState extends State<AdminReportsPage> {
  static bool _seeded = false;
  @override
  void initState() {
    super.initState();
    if (!_seeded) {
      _seeded = true;
      chatHub.reports.addAll([
        ChatReport(
          'BYH-24078',
          ChatSide.customer,
          'Asked to pay outside the app',
          'Rider asked me to send GCash to his personal number.',
          'Send to 0917 xxx po para mabilis',
        ),
        ChatReport(
          'EXP-5091',
          ChatSide.rider,
          'Rude or abusive',
          'Customer shouted at me in the call.',
          null,
        )..status = 'Resolved',
      ]);
    }
  }

  @override
  Widget build(BuildContext context) => AdminShell(
    active: 'Chat Reports',
    title: 'Chat Reports',
    child: ListenableBuilder(
      listenable: chatHub,
      builder: (context, _) => _page(
        [
          _Table(
            const [
              'Order',
              'From',
              'Reason',
              'Message / details',
              'Status',
              '',
            ],
            const [2, 2, 3, 5, 2, 2],
            [
              for (final r in chatHub.reports)
                [
                  Text('#${r.orderCode}', style: ts(13, w: w8)),
                  _tag(r.by.label),
                  Text(
                    r.reason,
                    style: ts(13, w: w7, color: BColors.red),
                  ),
                  _two(
                    r.message == null
                        ? '(whole conversation)'
                        : '"${r.message}"',
                    r.details.isEmpty ? '-' : r.details,
                  ),
                  r.status == 'Open'
                      ? _pending('open')
                      : Chip2(
                          'RESOLVED',
                          bg: BColors.okBg,
                          fg: BColors.okText,
                          size: 10,
                          radius: 6,
                        ),
                  r.status == 'Open'
                      ? _btn('Resolve', () {
                          r.status = 'Resolved';
                          chatHub.changed();
                        })
                      : const SizedBox(),
                ],
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Chat and calls are open only while an order is active. Reports can be sent during the order or after it ends. '
            'Admin can read the full thread of a reported order; other threads stay private.',
            style: ts(12, color: BColors.s500, h: 1.5),
          ),
        ],
        title: 'Chat Reports',
        sub: 'Suspicious messages and complaints from customers and riders',
      ),
    ),
  );
}

/// D26: admin keeps the store category list. A store picks up to 3.
class AdminStoreCategoriesPage extends StatefulWidget {
  const AdminStoreCategoriesPage({super.key});
  @override
  State<AdminStoreCategoriesPage> createState() =>
      _AdminStoreCategoriesPageState();
}

class _AdminStoreCategoriesPageState extends State<AdminStoreCategoriesPage> {
  final name = TextEditingController();

  void _add() {
    final n = name.text.trim();
    if (n.isEmpty ||
        storeCategories.any((c) => c.toLowerCase() == n.toLowerCase()))
      return;
    setState(() => storeCategories.insert(storeCategories.length - 1, n));
    name.clear();
  }

  Future<void> _rename(int i) async {
    final old = storeCategories[i];
    final c = TextEditingController(text: old);
    final n = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: Colors.white,
        title: Text('Rename category', style: ts(16, w: w9)),
        content: SizedBox(
          width: 360,
          child: Field(hint: 'Category name', controller: c),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: Text(
              'Cancel',
              style: ts(13, w: w7, color: BColors.s500),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(d, c.text.trim()),
            child: Text(
              'Save',
              style: ts(13, w: w8, color: BColors.green),
            ),
          ),
        ],
      ),
    );
    if (n == null || n.isEmpty || n == old) return;
    setState(() {
      storeCategories[i] = n;
      for (final r in restaurants) {
        final j = r.cats.indexOf(old);
        if (j >= 0) r.cats[j] = n;
      }
    });
  }

  @override
  Widget build(BuildContext context) => AdminShell(
    active: 'Store Categories',
    title: 'Store Categories',
    child: _page(
      [
        Row(
          children: [
            SizedBox(
              width: 320,
              child: Field(
                hint: 'New category, e.g. Seafood',
                controller: name,
              ),
            ),
            const SizedBox(width: 10),
            _btn('+ Add category', _add),
          ],
        ),
        const SizedBox(height: 16),
        _Table(const ['Category', 'Stores using it', ''], const [4, 6, 3], [
          for (var i = 0; i < storeCategories.length; i++)
            [
              Text(storeCategories[i], style: ts(13, w: w8)),
              Text(
                restaurants
                    .where((r) => r.cats.contains(storeCategories[i]))
                    .map((r) => r.name)
                    .join(', ')
                    .ifEmpty('—'),
                style: ts(12, color: BColors.s600),
              ),
              Row(
                children: [
                  _btn('Rename', () => _rename(i), dark: false),
                  const SizedBox(width: 6),
                  _btn('Remove', () {
                    final c = storeCategories[i];
                    if (restaurants.any((r) => r.cats.contains(c))) {
                      snack(
                        context,
                        'Stores still use "$c". They must pick another first.',
                      );
                      return;
                    }
                    setState(() => storeCategories.removeAt(i));
                  }, dark: false),
                ],
              ),
            ],
        ]),
        const SizedBox(height: 14),
        Text(
          'Customers filter stores with these chips on the Food and Pasalubong pages. A store can pick up to 3.',
          style: ts(12, color: BColors.s500, h: 1.5),
        ),
      ],
      title: 'Store Categories',
      sub: 'The list merchants pick from (up to 3 per store)',
    ),
  );
}

extension _IfEmpty on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

/// D27: admin checks each merchant deposit QR before customers see it (scam safety).
class AdminDepositQrPage extends StatefulWidget {
  const AdminDepositQrPage({super.key});
  @override
  State<AdminDepositQrPage> createState() => _AdminDepositQrPageState();
}

class _AdminDepositQrPageState extends State<AdminDepositQrPage> {
  @override
  Widget build(BuildContext context) {
    final rs = restaurants.where((r) => r.qrStatus != QrStatus.none).toList();
    return AdminShell(
      active: 'Deposit QR',
      title: 'Deposit QR',
      child: _page(
        [
          _Table(
            const [
              'QR',
              'Store',
              'Account name',
              'Large order rule',
              'Status',
              '',
            ],
            const [2, 3, 3, 3, 2, 3],
            [
              for (final r in rs)
                [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: r.depositQr != null
                        ? Image.memory(
                            r.depositQr!,
                            width: 56,
                            height: 56,
                            fit: BoxFit.cover,
                          )
                        : Image.asset(
                            r.depositQrAsset ?? 'assets/brand/sample_qr.png',
                            width: 56,
                            height: 56,
                            fit: BoxFit.cover,
                          ),
                  ),
                  Text(r.name, style: ts(13, w: w8)),
                  Text(
                    r.qrAccount.isEmpty ? '—' : r.qrAccount,
                    style: ts(12, color: BColors.s600),
                  ),
                  Text(
                    '${r.depositRuleText} from ${peso(r.depositMin)}',
                    style: ts(12, color: BColors.s600),
                  ),
                  switch (r.qrStatus) {
                    QrStatus.approved => Chip2(
                      'APPROVED',
                      bg: BColors.okBg,
                      fg: BColors.okText,
                      size: 10,
                      radius: 6,
                    ),
                    QrStatus.rejected => const Chip2(
                      'REJECTED',
                      bg: Color(0xFFFEF2F2),
                      fg: Color(0xFFDC2626),
                      size: 10,
                      radius: 6,
                    ),
                    _ => _pending('waiting'),
                  },
                  r.qrStatus == QrStatus.pending
                      ? Row(
                          children: [
                            _btn(
                              'Approve',
                              () => setState(
                                () => r.qrStatus = QrStatus.approved,
                              ),
                            ),
                            const SizedBox(width: 6),
                            _btn(
                              'Reject',
                              () => setState(
                                () => r.qrStatus = QrStatus.rejected,
                              ),
                              dark: false,
                            ),
                          ],
                        )
                      : const SizedBox(),
                ],
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Check that the account name matches the store owner (KYC) before you approve. '
            'Customers see the QR only after approval. A changed QR goes back to "waiting".',
            style: ts(12, color: BColors.s500, h: 1.5),
          ),
        ],
        title: 'Deposit QR',
        sub: 'Merchant Official Payment Deposit Accounts for large orders',
      ),
    );
  }
}

/// D29: customer tickets, handled by Byahe365 CSR (e.g. store cancelled after the deposit).
class AdminTicketsPage extends StatefulWidget {
  const AdminTicketsPage({super.key});
  @override
  State<AdminTicketsPage> createState() => _AdminTicketsPageState();
}

class _AdminTicketsPageState extends State<AdminTicketsPage> {
  static bool _seeded = false;
  @override
  void initState() {
    super.initState();
    if (!_seeded) {
      _seeded = true;
      chatHub.tickets.add(
        SupportTicket(
          'TCK-3100',
          'BYH-24070',
          'Mindoro Grill House',
          'Deposit not returned',
          'Store cancelled, said they ran out of liempo. No refund yet.',
          300,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => AdminShell(
    active: 'Support Tickets',
    title: 'Support Tickets',
    child: ListenableBuilder(
      listenable: chatHub,
      builder: (context, _) => _page(
        [
          _Table(
            const [
              'Ticket',
              'Order / store',
              'Topic',
              'Details',
              'Deposit',
              'Status',
              '',
            ],
            const [2, 3, 3, 5, 2, 2, 3],
            [
              for (final t in chatHub.tickets)
                [
                  Text(t.id, style: ts(13, w: w8)),
                  _two('#${t.orderCode}', t.store),
                  Text(
                    t.topic,
                    style: ts(13, w: w7, color: BColors.red),
                  ),
                  Text(
                    t.details.isEmpty ? '-' : t.details,
                    style: ts(12, color: BColors.s600),
                  ),
                  Text(peso(t.amount), style: ts(13, w: w8)),
                  t.status == 'Open'
                      ? _pending('open')
                      : (t.status == 'Resolved'
                            ? Chip2(
                                'RESOLVED',
                                bg: BColors.okBg,
                                fg: BColors.okText,
                                size: 10,
                                radius: 6,
                              )
                            : _pending(t.status)),
                  t.status == 'Resolved'
                      ? const SizedBox()
                      : Row(
                          children: [
                            if (t.status == 'Open') ...[
                              _btn('Contact store', () {
                                t.status = 'With store';
                                chatHub.changed();
                              }, dark: false),
                              const SizedBox(width: 6),
                            ],
                            _btn('Resolve', () {
                              t.status = 'Resolved';
                              chatHub.changed();
                            }),
                          ],
                        ),
                ],
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Deposits go straight to the store, not through Byahe365. The CSR reads the order chat and the proof, contacts the store, '
            'and follows up until the customer gets the deposit back. Repeat problems can suspend the store\'s deposit QR.',
            style: ts(12, color: BColors.s500, h: 1.5),
          ),
        ],
        title: 'Support Tickets',
        sub: 'Customer tickets for Byahe365 support (CSR)',
      ),
    ),
  );
}
