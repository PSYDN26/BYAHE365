import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/mock.dart';
import '../geo/geo.dart';
import '../widgets/common.dart';
import '../widgets/map_view.dart';
import 'web_shell.dart';

class AdminPortal extends StatelessWidget {
  final VoidCallback onLogout;
  const AdminPortal({super.key, required this.onLogout});
  @override
  Widget build(BuildContext context) {
    final late = liveOrders.where((o) => o.late).length;
    return WebShell(
      roleLabel: 'Super admin',
      userName: 'Sherwin N.',
      onLogout: onLogout,
      topBanner: late == 0
          ? null
          : Material(
              color: const Color(0xFFFEE4E2),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                child: Row(
                  children: [
                    const Icon(Icons.alarm, color: BColors.danger),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '$late order is late (over 45 min). Sound alert plays on Live orders.',
                        style: const TextStyle(fontWeight: FontWeight.w700, color: BColors.danger),
                      ),
                    ),
                  ],
                ),
              ),
            ),
      items: [
        NavItem('Dashboard', Icons.space_dashboard_outlined, () => const _Dash()),
        NavItem('Live orders', Icons.map_outlined, () => const _LiveOrders(), badge: late),
        NavItem('Users and KYC', Icons.verified_user_outlined, () => const _Kyc(), badge: kycQueue.where((k) => k.status == 'pending').length),
        NavItem('Applications', Icons.how_to_reg_outlined, () => const _Apps(), badge: applications.where((a) => a.status == 'pending').length),
        NavItem('Riders', Icons.two_wheeler, () => const _Riders()),
        NavItem('Permissions', Icons.admin_panel_settings_outlined, () => const _Perms()),
      ],
    );
  }
}

class _Dash extends StatelessWidget {
  const _Dash();
  @override
  Widget build(BuildContext context) => ListView(
    children: [
      const PageHeader('Dashboard', sub: 'Calapan · today'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            tileGrid([
              const StatTile('Users', '1,284', Icons.people_outline),
              StatTile('Pending KYC', '${kycQueue.where((k) => k.status == 'pending').length}', Icons.badge_outlined, color: BColors.orangeText),
              StatTile('Live orders', '${liveOrders.length}', Icons.receipt_long, color: BColors.greenLight),
              StatTile('Late orders', '${liveOrders.where((o) => o.late).length}', Icons.alarm, color: BColors.danger),
              StatTile('Riders online', '${riders.where((r) => r.status != 'offline').length}', Icons.two_wheeler),
              const StatTile('Cash GMV today', '₱38,420', Icons.payments_outlined, color: BColors.orangeText),
            ]),
            const SizedBox(height: 18),
            const _HexOpsMap(height: 380),
          ],
        ),
      ),
      const SizedBox(height: 28),
    ],
  );
}

/// All live orders on one hex map. Late orders and off-route hexes in red.
class _HexOpsMap extends StatelessWidget {
  final double height;
  const _HexOpsMap({this.height = 420});
  @override
  Widget build(BuildContext context) {
    final onRoute = <Hex>{};
    final lateCells = <Hex>{};
    for (final o in liveOrders.where((o) => o.status == OrderStatus.pickedUp)) {
      final cells = hexGrid.cellsAlong(o.route.points);
      (o.late ? lateCells : onRoute).addAll(cells);
    }
    final demand = hexGrid.corridor([
      for (final o in liveOrders.where((o) => o.status.index <= OrderStatus.ready.index)) hexGrid.cellOf(o.restaurant.location),
    ], 1);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 16,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: const [
                Text('Live hex map', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                _Key(BColors.green, 'Confirmed routes'),
                _Key(BColors.orange, 'Orders waiting'),
                _Key(BColors.danger, 'Late'),
              ],
            ),
          ),
          SizedBox(
            height: height,
            child: ByaheMap(
              fit: [for (final o in liveOrders) ...o.route.points],
              routes: const [],
              hexes: [
                HexLayerData(demand, BColors.orange.withValues(alpha: 0.18), BColors.orange.withValues(alpha: 0.6)),
                HexLayerData(onRoute, BColors.green.withValues(alpha: 0.16), BColors.green.withValues(alpha: 0.5)),
                HexLayerData(lateCells, BColors.danger.withValues(alpha: 0.22), BColors.danger),
              ],
              pins: [
                for (final r in restaurants) MapPin(r.location, Icons.storefront, BColors.orangeDeep),
                for (final o in liveOrders.where((o) => o.status == OrderStatus.pickedUp))
                  MapPin(pointAlong(o.route.points, 0.55), Icons.two_wheeler, o.late ? BColors.danger : BColors.ink),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Key extends StatelessWidget {
  final Color c;
  final String t;
  const _Key(this.c, this.t);
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.hexagon, color: c.withValues(alpha: 0.6), size: 16),
      const SizedBox(width: 4),
      Text(t, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
    ],
  );
}

class _LiveOrders extends StatelessWidget {
  const _LiveOrders();
  @override
  Widget build(BuildContext context) => ListView(
    children: [
      const PageHeader('Live orders', sub: 'Refreshes every 10 seconds'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _HexOpsMap(height: 320),
            const SizedBox(height: 16),
            Card(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  columns: const [
                    DataColumn(label: Text('Order')),
                    DataColumn(label: Text('Restaurant')),
                    DataColumn(label: Text('Status')),
                    DataColumn(label: Text('Rider')),
                    DataColumn(label: Text('Road km')),
                    DataColumn(label: Text('Fee')),
                    DataColumn(label: Text('Age')),
                  ],
                  rows: [
                    for (final o in liveOrders)
                      DataRow(
                        color: WidgetStatePropertyAll(o.late ? const Color(0xFFFEF3F2) : null),
                        cells: [
                          DataCell(Text(o.code, style: const TextStyle(fontWeight: FontWeight.w700))),
                          DataCell(Text(o.restaurant.name)),
                          DataCell(statusPill(o.status)),
                          DataCell(o.rider == null ? TextButton(onPressed: () => _assign(context, o), child: const Text('Assign')) : Text(o.rider!)),
                          DataCell(Text(o.route.km.toStringAsFixed(1))),
                          DataCell(Text(peso(o.fee))),
                          DataCell(
                            Text(
                              '${o.ageMin} min',
                              style: TextStyle(color: o.late ? BColors.danger : null, fontWeight: o.late ? FontWeight.w800 : null),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 28),
    ],
  );
}

Future<void> _assign(BuildContext context, Order o) async {
  final free = riders.where((r) => r.status == 'online').toList();
  final r = await showDialog<Rider>(
    context: context,
    builder: (c) => SimpleDialog(
      title: Text('Assign a rider to ${o.code}'),
      children: [
        for (final r in free)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, r),
            child: ListTile(leading: const Icon(Icons.two_wheeler), title: Text(r.name), subtitle: Text('${r.plate} · ${r.today} trips today')),
          ),
      ],
    ),
  );
  if (r != null && context.mounted) toast(context, '${r.name} assigned to ${o.code}. Push sent to the rider.');
}

class _Kyc extends StatefulWidget {
  const _Kyc();
  @override
  State<_Kyc> createState() => _KycState();
}

class _KycState extends State<_Kyc> {
  @override
  Widget build(BuildContext context) => ListView(
    children: [
      const PageHeader('Users and KYC', sub: 'Check the ID photo, then approve or reject'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          children: [
            for (final k in kycQueue)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  leading: Container(
                    width: 64,
                    height: 44,
                    decoration: BoxDecoration(color: BColors.mint, borderRadius: BorderRadius.circular(8)),
                    child: const Icon(Icons.badge, color: BColors.green),
                  ),
                  title: Text(k.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${k.role} · ${k.idType} · ${k.submitted}'),
                  trailing: k.status == 'pending'
                      ? Wrap(
                          spacing: 8,
                          children: [
                            OutlinedButton(
                              onPressed: () => setState(() => k.status = 'rejected'),
                              style: OutlinedButton.styleFrom(minimumSize: const Size(90, 40)),
                              child: const Text('Reject'),
                            ),
                            FilledButton(
                              onPressed: () => setState(() => k.status = 'approved'),
                              style: FilledButton.styleFrom(minimumSize: const Size(90, 40)),
                              child: const Text('Approve'),
                            ),
                          ],
                        )
                      : Pill(
                          k.status == 'approved' ? 'Approved' : 'Rejected',
                          bg: k.status == 'approved' ? BColors.mint : const Color(0xFFFEE4E2),
                          fg: k.status == 'approved' ? BColors.green : BColors.danger,
                        ),
                ),
              ),
          ],
        ),
      ),
    ],
  );
}

class _Apps extends StatefulWidget {
  const _Apps();
  @override
  State<_Apps> createState() => _AppsState();
}

class _AppsState extends State<_Apps> {
  @override
  Widget build(BuildContext context) => ListView(
    children: [
      const PageHeader('Partner applications', sub: 'Each partner uses a new account with one role'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          children: [
            for (final a in applications)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  leading: CircleAvatar(
                    backgroundColor: BColors.cream,
                    child: Icon(a.type == 'Merchant' ? Icons.storefront : Icons.two_wheeler, color: BColors.orangeText),
                  ),
                  title: Text(a.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${a.type} · ${a.detail} · ${a.submitted}'),
                  trailing: a.status == 'pending'
                      ? Wrap(
                          spacing: 8,
                          children: [
                            OutlinedButton(
                              onPressed: () => setState(() => a.status = 'rejected'),
                              style: OutlinedButton.styleFrom(minimumSize: const Size(90, 40)),
                              child: const Text('Reject'),
                            ),
                            FilledButton(
                              onPressed: () => setState(() => a.status = 'approved'),
                              style: FilledButton.styleFrom(minimumSize: const Size(90, 40)),
                              child: const Text('Approve'),
                            ),
                          ],
                        )
                      : Pill(
                          a.status == 'approved' ? 'Approved' : 'Rejected',
                          bg: a.status == 'approved' ? BColors.mint : const Color(0xFFFEE4E2),
                          fg: a.status == 'approved' ? BColors.green : BColors.danger,
                        ),
                ),
              ),
          ],
        ),
      ),
    ],
  );
}

class _Riders extends StatelessWidget {
  const _Riders();
  @override
  Widget build(BuildContext context) => ListView(
    children: [
      const PageHeader('Riders', sub: 'Calapan'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Card(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: const [
                DataColumn(label: Text('Rider')),
                DataColumn(label: Text('Plate')),
                DataColumn(label: Text('Status')),
                DataColumn(label: Text('Trips today')),
                DataColumn(label: Text('Route match (7 days)')),
              ],
              rows: [
                for (final (i, r) in riders.indexed)
                  DataRow(
                    cells: [
                      DataCell(Text(r.name, style: const TextStyle(fontWeight: FontWeight.w700))),
                      DataCell(Text(r.plate)),
                      DataCell(
                        Pill(
                          r.status,
                          bg: r.status == 'offline' ? const Color(0xFFF1F3F2) : BColors.mint,
                          fg: r.status == 'offline' ? BColors.muted : BColors.green,
                        ),
                      ),
                      DataCell(Text('${r.today}')),
                      DataCell(
                        Text(
                          r.status == 'offline' ? '—' : '${[97, 94, 88, 99, 0][i]}%',
                          style: TextStyle(color: [97, 94, 88, 99, 0][i] < 90 ? BColors.orangeText : null, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}

class _Perms extends StatefulWidget {
  const _Perms();
  @override
  State<_Perms> createState() => _PermsState();
}

class _PermsState extends State<_Perms> {
  final roles = ['super_admin', 'admin_manager', 'admin_executive'];
  final perms = ['View users', 'Approve KYC', 'Approve applications', 'Live orders', 'Assign riders', 'Edit permissions'];
  late final grid = {
    for (final r in roles)
      r: {for (final p in perms) p: r == 'super_admin' || (p != 'Edit permissions' && !(r == 'admin_executive' && p == 'Approve applications'))},
  };
  @override
  Widget build(BuildContext context) => ListView(
    children: [
      const PageHeader('Roles and permissions', sub: 'Super admin only'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Card(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: [
                const DataColumn(label: Text('Permission')),
                for (final r in roles) DataColumn(label: Text(r)),
              ],
              rows: [
                for (final p in perms)
                  DataRow(
                    cells: [
                      DataCell(Text(p, style: const TextStyle(fontWeight: FontWeight.w600))),
                      for (final r in roles)
                        DataCell(Checkbox(value: grid[r]![p], onChanged: r == 'super_admin' ? null : (v) => setState(() => grid[r]![p] = v!))),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}
