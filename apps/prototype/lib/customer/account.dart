import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/mock.dart';
import '../widgets/shell.dart';
import '../widgets/ui.dart';
import 'auth.dart';
import 'customer_app.dart';
import 'tracking.dart';

List<Order> myOrders() => [?activeOrder.order, ...pastOrders];

/// React ActivityPage. Service filter: Food, Express, Pasalubong (MVP services).
class ActivityPage extends StatefulWidget {
  const ActivityPage({super.key});
  @override
  State<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends State<ActivityPage> {
  int status = 0, service = 0;
  static const _kinds = [
    null,
    StoreKind.food,
    StoreKind.parcel,
    StoreKind.pasalubong,
  ];
  @override
  Widget build(BuildContext context) {
    final all = myOrders();
    final list = all.where((o) {
      if (_kinds[service] != null && o.kind != _kinds[service]) return false;
      final active =
          o.status != OrderStatus.delivered &&
          o.status != OrderStatus.cancelled;
      return switch (status) {
        1 => active,
        2 => o.status == OrderStatus.delivered,
        3 => o.status == OrderStatus.cancelled,
        _ => true,
      };
    }).toList();
    return cShell(
      context,
      active: 0,
      child: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Activity', style: ts(20, w: w9)),
                const SizedBox(height: 2),
                Text(
                  '${all.length} transactions',
                  style: ts(12, color: BColors.s500),
                ),
                ChipRow(
                  const ['All', 'Food', 'Express', 'Pasalubong'],
                  service,
                  (i) => setState(() => service = i),
                  icons: const [FA.list, FA.bowlFood, FA.boxOpen, FA.gift],
                  padding: const EdgeInsets.only(top: 14, bottom: 8),
                ),
                ChipRow(
                  const ['All', 'Active', 'Done', 'Cancelled'],
                  status,
                  (i) => setState(() => status = i),
                  padding: const EdgeInsets.only(bottom: 14),
                ),
              ],
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? Center(
                    child: Text(
                      'No activity found',
                      style: ts(14, w: w7, color: BColors.s400),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      for (final o in list)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Box(
                            onTap: () =>
                                Navigator.of(context)
                                    .push(instant(TrackingPage(o))),
                            radius: 14,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 13,
                            ),
                            shadow: const [],
                            child: Row(
                              children: [
                                IconTile(
                                  o.isParcel
                                      ? FA.boxOpen
                                      : (o.kind == StoreKind.pasalubong
                                            ? FA.gift
                                            : FA.bowlFood),
                                  size: 44,
                                  iconSize: 18,
                                  radius: 12,
                                ),
                                const SizedBox(width: 13),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(o.title, style: ts(13, w: w8)),
                                      Text(
                                        o.itemsText,
                                        style: ts(11, color: BColors.s500),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 4),
                                      Row(
                                        children: [
                                          Chip2(
                                            o.status.label.toUpperCase(),
                                            bg: statusColor(o.status)
                                                .withValues(alpha: 0.1),
                                            fg: statusColor(o.status),
                                            size: 9,
                                            radius: 5,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            _ago(o.placed),
                                            style: ts(10, color: BColors.s400),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(peso(o.total), style: ts(14, w: w9)),
                                    const SizedBox(height: 4),
                                    fa(
                                      FA.chevronRight,
                                      size: 10,
                                      color: BColors.s300,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      navGap,
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

String _ago(DateTime d) {
  final m = DateTime.now().difference(d).inMinutes;
  if (m < 1) return 'Just now';
  if (m < 60) return '${m}m ago';
  if (m < 60 * 24) return '${m ~/ 60}h ago';
  return '${m ~/ (60 * 24)}d ago';
}

/// React MyOrdersPage: Active orders and Past orders.
class MyOrdersPage extends StatelessWidget {
  const MyOrdersPage({super.key});
  @override
  Widget build(BuildContext context) {
    final active = activeOrder.order;
    return cShell(
      context,
      active: 2,
      child: Column(
        children: [
          PageHead(
            'My Orders',
            onBack: () =>
                Navigator.of(context)
                    .pushAndRemoveUntil(instant(const _Home()), (r) => false),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (active != null) ...[
                  const Eyebrow('Active Orders'),
                  const SizedBox(height: 12),
                  _orderCard(context, active),
                  const SizedBox(height: 20),
                ],
                const Eyebrow('Past Orders'),
                const SizedBox(height: 12),
                for (final o in pastOrders)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _orderCard(context, o),
                  ),
                navGap,
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _orderCard(BuildContext context, Order o) {
    final c = statusColor(o.status);
    return Box(
      onTap: () => Navigator.of(context).push(instant(TrackingPage(o))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(o.title, style: ts(14, w: w8)),
              ),
              Chip2(o.status.label, bg: c.withValues(alpha: 0.08), fg: c),
            ],
          ),
          Text('#${o.code}', style: ts(11, color: BColors.s400)),
          const SizedBox(height: 10),
          Text(o.itemsText, style: ts(12, color: BColors.s500)),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  peso(o.total),
                  style: ts(13, w: w9, color: BColors.green),
                ),
              ),
              Text(_ago(o.placed), style: ts(11, color: BColors.s400)),
            ],
          ),
        ],
      ),
    );
  }
}

class _Home extends StatelessWidget {
  const _Home();
  @override
  Widget build(BuildContext context) => customerNav[2].page();
}

const _nType = {
  NoticeType.order: (FA.bagShopping, BColors.blue, Color(0xFFEFF6FF)),
  NoticeType.kyc: (FA.shieldHalved, BColors.green, Color(0x1F03564B)),
  NoticeType.system: (FA.circleInfo, BColors.s500, BColors.s100),
};

/// React NotificationsPage. "Bookings" and "Payments" tabs are hidden (no tickets, cash only).
class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});
  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  int f = 0;
  @override
  Widget build(BuildContext context) {
    return cShell(
      context,
      active: -1,
      child: ListenableBuilder(
        listenable: inbox,
        builder: (context, _) {
          final types = [
            null,
            NoticeType.order,
            NoticeType.kyc,
            NoticeType.system,
          ];
          final list = inbox.items
              .where((n) => types[f] == null || n.type == types[f])
              .toList();
          final groups = <String, List<Notice>>{
            'Today': list.where((n) => n.today).toList(),
            'Yesterday': list.where((n) => !n.today).toList(),
          };
          return Column(
            children: [
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Notifications', style: ts(22, w: w9)),
                              const SizedBox(height: 4),
                              Text(
                                '${inbox.unread} unread',
                                style: ts(13, color: BColors.s500),
                              ),
                            ],
                          ),
                        ),
                        OutlinedButton(
                          onPressed: inbox.unread == 0 ? null : inbox.readAll,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: BColors.green,
                            minimumSize: const Size(0, 36),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            side: const BorderSide(
                              color: BColors.s200,
                              width: 1.5,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            textStyle: ts(13, w: w7),
                          ),
                          child: const Text('Mark all read'),
                        ),
                      ],
                    ),
                    ChipRow(
                      const ['All', 'Orders', 'KYC', 'System'],
                      f,
                      (i) => setState(() => f = i),
                      icons: const [
                        FA.solidBell,
                        FA.bagShopping,
                        FA.shieldHalved,
                        FA.circleInfo,
                      ],
                      padding: const EdgeInsets.only(top: 16, bottom: 16),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  children: [
                    for (final g in groups.entries)
                      if (g.value.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 16, 0, 10),
                          child: Eyebrow(g.key),
                        ),
                        for (final n in g.value) _tile(n),
                      ],
                    navGap,
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _tile(Notice n) {
    final t = _nType[n.type]!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Box(
        onTap: () => inbox.read(n),
        color: n.read ? const Color(0xFFFAFBFC) : Colors.white,
        border: n.read ? BColors.s100 : null,
        shadow: n.read
            ? const []
            : const [
                BoxShadow(
                  color: Color(0x0F000000),
                  blurRadius: 10,
                  offset: Offset(0, 2),
                ),
              ],
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconTile(
              t.$1,
              color: t.$2,
              bg: t.$3,
              size: 42,
              iconSize: 16,
              radius: 12,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(n.title, style: ts(13, w: w8)),
                      ),
                      Text(n.when, style: ts(11, color: BColors.s400)),
                      if (!n.read) ...[
                        const SizedBox(width: 6),
                        Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                            color: BColors.green,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(n.body, style: ts(12, color: BColors.s600, h: 1.5)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// React ProfilePage. Persona switching and "Your Roles" are removed (one role per account).
/// Delete Account is added (App Store / Play rule).
class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});
  @override
  Widget build(BuildContext context) {
    return cShell(
      context,
      active: 4,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          Stack(
            children: [
              Container(
                height: 258,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [BColors.green, Color(0xFF036A5C)],
                  ),
                ),
              ),
              Column(
                children: [
                  const SizedBox(height: 48),
                  Container(
                    width: 80,
                    height: 80,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: BColors.orange,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0x4DFFFFFF),
                        width: 3,
                      ),
                    ),
                    child: Text(
                      'JD',
                      style: ts(26, w: w9, color: Colors.white),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Juan Dela Cruz',
                    style: ts(20, w: w9, color: Colors.white),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'BYAHE-C1029',
                    style: ts(12, color: const Color(0xBFFFFFFF)),
                  ),
                  const SizedBox(height: 32),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      children: [
                        _section(
                          'Account Info',
                          Column(
                            children: [
                              _info(
                                FA.solidEnvelope,
                                'Email',
                                const Text('juan@example.com'),
                              ),
                              _info(
                                FA.phone,
                                'Phone',
                                const Text('09171234567'),
                              ),
                              _info(
                                FA.shieldHalved,
                                'KYC Status',
                                const Chip2(
                                  'Approved',
                                  bg: BColors.s100,
                                  fg: BColors.s600,
                                  radius: 6,
                                ),
                                last: true,
                              ),
                            ],
                          ),
                        ),
                        _section(
                          'Addresses',
                          Column(
                            children: [
                              for (final a in addresses)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  decoration: const BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(color: BColors.s100),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      fa(
                                        a.label == 'Home'
                                            ? FA.solidHouse
                                            : FA.briefcase,
                                        size: 14,
                                        color: BColors.green,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Text(
                                                  a.label,
                                                  style: ts(13, w: w8),
                                                ),
                                                if (a == homeAddress) ...[
                                                  const SizedBox(width: 6),
                                                  Chip2(
                                                    'DEFAULT',
                                                    bg: BColors.green
                                                        .withValues(
                                                          alpha: 0.08,
                                                        ),
                                                    fg: BColors.green,
                                                    size: 9,
                                                    radius: 4,
                                                  ),
                                                ],
                                              ],
                                            ),
                                            Text(
                                              a.line,
                                              style: ts(
                                                11,
                                                color: BColors.s500,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              const SizedBox(height: 14),
                              GestureDetector(
                                onTap: () => snack(
                                  context,
                                  'Opens the address picker (PSGC + map pin)',
                                ),
                                child: Container(
                                  height: 42,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: BColors.green.withValues(
                                        alpha: 0.6,
                                      ),
                                      width: 1.2,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      fa(
                                        FA.plus,
                                        size: 11,
                                        color: BColors.green,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Add / Manage Addresses',
                                        style: ts(
                                          12,
                                          w: w8,
                                          color: BColors.green,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          trailing: Text(
                            'Manage',
                            style: ts(12, w: w8, color: BColors.green),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Box(
                          color: const Color(0xFFF0FDF4),
                          border: const Color(0xFFBBF7D0),
                          shadow: const [],
                          radius: 18,
                          onTap: () =>
                              snack(context, 'Opens KYC: ID photo + selfie'),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const IconTile(
                                FA.solidIdCard,
                                size: 38,
                                iconSize: 16,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Verify Your Identity',
                                      style: ts(13, w: w8),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'KYC verification unlocks higher transaction limits, partner benefits, and builds trust with other users.',
                                      style: ts(
                                        12,
                                        color: BColors.s600,
                                        h: 1.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        _row(
                          context,
                          FA.solidCircleQuestion,
                          'Help & Support',
                          'Report a problem with an order',
                        ),
                        const SizedBox(height: 16),
                        _outlineBtn(
                          FA.rightFromBracket,
                          'Sign Out',
                          const Color(0xFFDC2626),
                          () => Navigator.of(context).pushAndRemoveUntil(
                            instant(const LoginPage()),
                            (r) => false,
                          ),
                        ),
                        const SizedBox(height: 10),
                        GestureDetector(
                          onTap: () => _delete(context),
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Text(
                              'Delete my account',
                              style: ts(12, w: w7, color: BColors.s400),
                            ),
                          ),
                        ),
                        navGap,
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _delete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        title: Text('Delete account?', style: ts(18, w: w9)),
        content: Text(
          'We delete your profile, addresses and KYC photos. Order records are kept for 5 years for tax rules, without your name. This cannot be undone.',
          style: ts(13, color: BColors.s600, h: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(
              'Delete',
              style: ts(14, w: w8, color: const Color(0xFFDC2626)),
            ),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      Navigator.of(context)
          .pushAndRemoveUntil(instant(const SplashPage()), (r) => false);
    }
  }

  Widget _section(String title, Widget child, {Widget? trailing}) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Box(
      radius: 20,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      shadow: const [
        BoxShadow(
          color: Color(0x0D000000),
          blurRadius: 16,
          offset: Offset(0, 4),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Eyebrow(title)),
              ?trailing,
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    ),
  );

  Widget _info(FaIconData icon, String k, Widget v, {bool last = false}) =>
      Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: last ? Colors.transparent : BColors.s100),
          ),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 30,
              child: fa(icon, size: 13, color: BColors.green),
            ),
            SizedBox(
              width: 92,
              child: Text(k, style: ts(12, color: BColors.s500)),
            ),
            DefaultTextStyle(
              style: ts(13, w: w7),
              child: v,
            ),
          ],
        ),
      );

  Widget _row(
    BuildContext context,
    FaIconData icon,
    String title,
    String sub,
  ) => Box(
    radius: 18,
    onTap: () => showHelpSheet(context),
    padding: const EdgeInsets.all(20),
    child: Row(
      children: [
        IconTile(
          icon,
          size: 40,
          iconSize: 16,
          color: BColors.s600,
          bg: BColors.s100,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: ts(14, w: w8)),
              Text(sub, style: ts(12, color: BColors.s500)),
            ],
          ),
        ),
        fa(FA.chevronRight, size: 12, color: BColors.s400),
      ],
    ),
  );

  Widget _outlineBtn(
    FaIconData icon,
    String text,
    Color c,
    VoidCallback onTap,
  ) => GestureDetector(
    onTap: onTap,
    child: Container(
      height: 50,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFECACA), width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          fa(icon, size: 14, color: c),
          const SizedBox(width: 8),
          Text(
            text,
            style: ts(14, w: w8, color: c),
          ),
        ],
      ),
    ),
  );
}

/// Help & Support. Stores want a way for users to reach support.
/// Phone and email are PLACEHOLDERS: Sherwin must give the real ones.
void showHelpSheet(BuildContext context) {
  Widget line(FaIconData icon, String title, String sub, String done) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Box(
          onTap: () {
            Navigator.pop(context);
            snack(context, done);
          },
          padding: const EdgeInsets.all(14),
          shadow: const [],
          border: BColors.s200,
          child: Row(
            children: [
              IconTile(icon, size: 38, iconSize: 15),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: ts(14, w: w8)),
                    Text(sub, style: ts(12, color: BColors.s500)),
                  ],
                ),
              ),
              fa(FA.chevronRight, size: 11, color: BColors.s300),
            ],
          ),
        ),
      );
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (c) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Help & Support', style: ts(17, w: w9)),
          const SizedBox(height: 4),
          Text(
            'We reply every day, 7 AM to 10 PM.',
            style: ts(12, color: BColors.s500),
          ),
          const SizedBox(height: 14),
          line(
            FA.receipt,
            'Problem with an order',
            'Wrong item, late, or missing parcel',
            'Report sent. Support will message you.',
          ),
          line(
            FA.phone,
            'Call support',
            '(placeholder number)',
            'Opens the phone app (real number needed)',
          ),
          line(
            FA.envelope,
            'Email support',
            '(placeholder email)',
            'Opens the mail app (real email needed)',
          ),
        ],
      ),
    ),
  );
}
