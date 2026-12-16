import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/mock.dart';
import '../geo/geo.dart';
import '../geo/roads.dart';
import '../widgets/common.dart';
import '../widgets/map_view.dart';
import 'tracking.dart';

class FoodListScreen extends StatefulWidget {
  const FoodListScreen({super.key});
  @override
  State<FoodListScreen> createState() => _FoodListScreenState();
}

class _FoodListScreenState extends State<FoodListScreen> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final list = restaurants.where((r) => '${r.name} ${r.cuisine}'.toLowerCase().contains(q.toLowerCase())).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Food')),
      floatingActionButton: const CartFab(),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
            onChanged: (v) => setState(() => q = v),
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search food or restaurant'),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              'Silog',
              'Grill',
              'Pares',
              'Coffee',
              'Open now',
            ].map((t) => ActionChip(label: Text(t), onPressed: () => setState(() => q = t == 'Open now' ? '' : t))).toList(),
          ),
          const SizedBox(height: 16),
          for (final r in list) ...[RestaurantCard(r), const SizedBox(height: 12)],
          if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: Text('No match')),
            ),
          const SizedBox(height: 70),
        ],
      ),
    );
  }
}

class RestaurantCard extends StatelessWidget {
  final Restaurant r;
  const RestaurantCard(this.r, {super.key});
  @override
  Widget build(BuildContext context) {
    final km = RoadNet.I.routes(r.location, cart.address.pin).first.km;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => RestaurantScreen(r))),
        child: Row(
          children: [
            Container(
              width: 96,
              height: 96,
              color: r.tint,
              child: Icon(r.icon, size: 42, color: BColors.greenDark),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    const SizedBox(height: 2),
                    Text(r.cuisine, style: const TextStyle(color: BColors.muted, fontSize: 13)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(Icons.star_rounded, color: BColors.orange, size: 18),
                        Text(' ${r.rating}  ·  ${r.eta}  ·  ${km.toStringAsFixed(1)} km', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: r.open ? const SizedBox.shrink() : const Pill('Closed', bg: Color(0xFFF1F3F2), fg: BColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class CartFab extends StatelessWidget {
  const CartFab({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: cart,
    builder: (context, _) => cart.count == 0
        ? const SizedBox.shrink()
        : FloatingActionButton.extended(
            backgroundColor: BColors.green,
            foregroundColor: Colors.white,
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CheckoutScreen())),
            icon: const Icon(Icons.shopping_bag),
            label: Text('${cart.count} items · ${peso(cart.subtotal)}', style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
  );
}

class RestaurantScreen extends StatelessWidget {
  final Restaurant r;
  const RestaurantScreen(this.r, {super.key});
  @override
  Widget build(BuildContext context) {
    final cats = r.menu.map((m) => m.category).toSet();
    return Scaffold(
      floatingActionButton: const CartFab(),
      body: ListenableBuilder(
        listenable: cart,
        builder: (context, _) => CustomScrollView(
          slivers: [
            SliverAppBar(
              pinned: true,
              expandedHeight: 170,
              backgroundColor: r.tint,
              flexibleSpace: FlexibleSpaceBar(
                titlePadding: const EdgeInsetsDirectional.only(start: 56, bottom: 14),
                title: Text(
                  r.name,
                  style: const TextStyle(color: BColors.ink, fontWeight: FontWeight.w800, fontSize: 17),
                ),
                background: Container(
                  color: r.tint,
                  child: Icon(r.icon, size: 80, color: BColors.greenDark.withValues(alpha: 0.35)),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 90),
              sliver: SliverList.list(
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Pill('★ ${r.rating}', bg: BColors.cream, fg: BColors.orangeText),
                      Pill(r.eta, icon: Icons.schedule),
                      const Pill('Cash only', icon: Icons.payments_outlined),
                      if (!r.open) const Pill('Closed now', bg: Color(0xFFFEE4E2), fg: BColors.danger),
                    ],
                  ),
                  for (final c in cats) ...[SectionTitle(c), for (final m in r.menu.where((m) => m.category == c)) _MenuRow(r, m)],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  final Restaurant r;
  final MenuItem m;
  const _MenuRow(this.r, this.m);
  @override
  Widget build(BuildContext context) {
    final qty = cart.lines.where((l) => l.item == m).fold(0, (a, l) => a + l.qty);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(m.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(m.desc, style: const TextStyle(color: BColors.muted, fontSize: 13)),
                const SizedBox(height: 4),
                Text(
                  peso(m.price),
                  style: const TextStyle(color: BColors.orangeText, fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
          if (qty == 0)
            OutlinedButton(
              onPressed: r.open ? () => cart.add(r, m) : null,
              style: OutlinedButton.styleFrom(minimumSize: const Size(72, 42)),
              child: const Text('Add'),
            )
          else
            Container(
              decoration: BoxDecoration(color: BColors.mint, borderRadius: BorderRadius.circular(14)),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => cart.dec(m),
                    icon: const Icon(Icons.remove, color: BColors.green),
                  ),
                  Text('$qty', style: const TextStyle(fontWeight: FontWeight.w800)),
                  IconButton(
                    onPressed: () => cart.add(r, m),
                    icon: const Icon(Icons.add, color: BColors.green),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Cart and checkout. The delivery fee uses the ROAD route, not a straight line.
class CheckoutScreen extends StatelessWidget {
  const CheckoutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: cart,
      builder: (context, _) {
        if (cart.restaurant == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Cart')),
            body: const Center(child: Text('Your cart is empty')),
          );
        }
        final r = cart.restaurant!;
        final route = RoadNet.I.routes(r.location, cart.address.pin).first;
        final straight = straightMeters(r.location, cart.address.pin) / 1000;
        final fee = FareConfig.deliveryFee(route.km);
        final hexes = hexGrid.cellsAlong(route.points);
        return Scaffold(
          appBar: AppBar(title: const Text('Checkout')),
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(r.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 8),
              for (final l in cart.lines)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(color: BColors.mint, borderRadius: BorderRadius.circular(8)),
                        child: Text(
                          '${l.qty}×',
                          style: const TextStyle(fontWeight: FontWeight.w800, color: BColors.green),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text(l.item.name)),
                      Text(peso(l.qty * l.item.price), style: const TextStyle(fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              const SectionTitle('Deliver to'),
              Card(
                child: RadioGroup<SavedAddress>(
                  groupValue: cart.address,
                  onChanged: (v) => cart.setAddress(v!),
                  child: Column(
                    children: [
                      for (final a in addresses)
                        RadioListTile<SavedAddress>(
                          value: a,
                          title: Text(a.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text(a.line),
                        ),
                    ],
                  ),
                ),
              ),
              SectionTitle('Road route', trailing: Pill('${hexes.length} hexes', icon: Icons.hexagon_outlined)),
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: SizedBox(
                  height: 220,
                  child: ByaheMap(
                    key: ValueKey(cart.address.label),
                    fit: route.points,
                    routes: [route],
                    straightLine: [r.location, cart.address.pin],
                    hexes: [HexLayerData(hexes, BColors.green.withValues(alpha: 0.14), BColors.green.withValues(alpha: 0.5))],
                    pins: [MapPin(r.location, Icons.storefront, BColors.orange), MapPin(cart.address.pin, Icons.home, BColors.green)],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _Legend(color: BColors.green, text: 'Road route ${route.km.toStringAsFixed(2)} km'),
                  const SizedBox(width: 14),
                  _Legend(color: BColors.muted, text: 'Straight line ${straight.toStringAsFixed(2)} km', dashed: true),
                ],
              ),
              const SizedBox(height: 6),
              const Text('We charge by the road route. The rider confirms this route before pickup.', style: TextStyle(fontSize: 12, color: BColors.muted)),
              const SectionTitle('Notes for the restaurant'),
              const TextField(maxLines: 2, decoration: InputDecoration(hintText: 'Example: no onions, extra rice')),
              const SectionTitle('Payment'),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.payments, color: BColors.green),
                  title: const Text('Cash on delivery', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: const Text('The only payment for now'),
                  trailing: const Icon(Icons.check_circle, color: BColors.green),
                ),
              ),
              const SizedBox(height: 16),
              InfoRow('Subtotal', peso(cart.subtotal)),
              InfoRow('Delivery fee (${route.km.toStringAsFixed(1)} km road)', peso(fee)),
              Text(
                '  ${peso(FareConfig.baseFee)} first ${FareConfig.baseKm.toStringAsFixed(0)} km + ${peso(FareConfig.perKm)}/km after',
                style: const TextStyle(fontSize: 12, color: BColors.muted),
              ),
              const Divider(height: 24),
              InfoRow('Total to pay in cash', peso(cart.subtotal + fee), bold: true, color: BColors.orangeText),
              const SizedBox(height: 20),
              OrangeButton('Place order', icon: Icons.check, onPressed: () => _place(context, route, fee)),
              const SizedBox(height: 20),
            ],
          ),
        );
      },
    );
  }

  Future<void> _place(BuildContext context, RouteOption route, double fee) async {
    final o = Order('BYH-24082', 'You', cart.restaurant!, cart.address, List.of(cart.lines), route, fee, DateTime.now(), OrderStatus.pending);
    cart.clear();
    activeOrder.start(o);
    await Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => OrderPlacedScreen(order: o)));
  }
}

class _Legend extends StatelessWidget {
  final Color color;
  final String text;
  final bool dashed;
  const _Legend({required this.color, required this.text, this.dashed = false});
  @override
  Widget build(BuildContext context) => Flexible(
    child: Row(
      children: [
        Container(
          width: 18,
          height: 4,
          decoration: BoxDecoration(
            color: dashed ? null : color,
            border: dashed ? Border(top: BorderSide(color: color, width: 2)) : null,
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        ),
      ],
    ),
  );
}

class OrderPlacedScreen extends StatefulWidget {
  final Order order;
  const OrderPlacedScreen({super.key, required this.order});
  @override
  State<OrderPlacedScreen> createState() => _OrderPlacedScreenState();
}

class _OrderPlacedScreenState extends State<OrderPlacedScreen> {
  @override
  void initState() {
    super.initState();
    // Ask for push permission after the first order, not at first launch.
    WidgetsBinding.instance.addPostFrameCallback((_) => _askAlerts());
  }

  Future<void> _askAlerts() async {
    final ok = await confirmDialog(
      context,
      'Turn on order alerts?',
      'We will tell you when the restaurant accepts, when the rider picks up, and when your food arrives.',
      ok: 'Turn on',
    );
    if (ok && mounted) toast(context, 'Alerts are on');
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Spacer(),
              Container(
                width: 96,
                height: 96,
                decoration: const BoxDecoration(color: BColors.mint, shape: BoxShape.circle),
                child: const Icon(Icons.check_rounded, size: 56, color: BColors.green),
              ),
              const SizedBox(height: 20),
              Text('Order placed!', style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 8),
              Text('${o.code} · ${o.restaurant.name}', style: const TextStyle(color: BColors.muted)),
              const SizedBox(height: 4),
              Text(
                'Prepare ${peso(o.total)} in cash',
                style: const TextStyle(fontWeight: FontWeight.w800, color: BColors.orangeText, fontSize: 16),
              ),
              const Spacer(),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => TrackingScreen(order: o))),
                child: const Text('Track my order'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
