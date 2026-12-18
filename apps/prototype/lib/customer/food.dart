import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/chat.dart';
import '../data/mock.dart';
import '../data/store.dart';
import '../geo/roads.dart';
import '../widgets/ui.dart';
import 'customer_app.dart';
import 'home.dart';
import 'tracking.dart';


/// Food page (the old name), kept so existing links still work.
typedef FoodPage = ShopListPage;

/// React FoodPage: green sticky header, category chips, 2-column grid.
/// The same page lists Pasalubong (souvenir) shops.
class ShopListPage extends StatefulWidget {
  final ShopKind kind;
  const ShopListPage({super.key, this.kind = ShopKind.food});
  @override
  State<ShopListPage> createState() => _ShopListPageState();
}

class _ShopListPageState extends State<ShopListPage> {
  int cat = 0;
  String q = '';

  @override
  Widget build(BuildContext context) {
    final food = widget.kind == ShopKind.food;
    // Categories come from the admin list; a store can be in up to 3.
    final cats = ['All', ...storeCategories.of(widget.kind)];
    if (cat >= cats.length) cat = 0;
    final list = shopsOf(widget.kind).where((r) {
      final okCat = cat == 0 || r.categories.contains(cats[cat]);
      final text = '${r.name} ${r.cuisine} ${r.menu.map((m) => m.name).join(' ')}'.toLowerCase();
      return okCat && text.contains(q.toLowerCase());
    }).toList();
    return cShell(
      context,
      active: 1,
      child: ListenableBuilder(
        listenable: cart,
        builder: (context, _) => Column(
          children: [
            Container(
              color: BColors.green,
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(food ? 'Food Delivery' : 'Pasalubong', style: ts(20, w: w9, color: Colors.white)),
                            Text(
                              food ? 'Order from local restaurants' : 'Mindoro delicacies and crafts, delivered same day',
                              style: ts(12, color: const Color(0xB3FFFFFF)),
                            ),
                          ],
                        ),
                      ),
                      if (cart.count > 0)
                        GestureDetector(
                          onTap: () => Navigator.of(context).push(instant(const CartPage())),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(color: BColors.orangeText, borderRadius: BorderRadius.circular(12)),
                            child: Row(
                              children: [
                                fa(FA.bagShopping, size: 13, color: Colors.white),
                                const SizedBox(width: 6),
                                Text('${cart.count}', style: ts(13, w: w8, color: Colors.white)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    onChanged: (v) => setState(() => q = v),
                    style: ts(14, color: Colors.white),
                    cursorColor: Colors.white,
                    decoration: InputDecoration(
                      hintText: food ? 'Search restaurants or dishes...' : 'Search calamansi, kakanin, crafts...',
                      hintStyle: ts(14, color: const Color(0x99FFFFFF)),
                      prefixIcon: Padding(padding: const EdgeInsets.all(12), child: fa(FA.magnifyingGlass, size: 14, color: const Color(0x99FFFFFF))),
                      prefixIconConstraints: const BoxConstraints(minWidth: 36),
                      filled: true,
                      fillColor: const Color(0x26FFFFFF),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  ChipRow(cats, cat, (i) => setState(() => cat = i), padding: const EdgeInsets.fromLTRB(16, 12, 16, 12)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: list.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 60),
                            child: Column(
                              children: [
                                IconTile(food ? FA.utensils : FA.gift, size: 72, iconSize: 28, radius: 20, color: BColors.green.withValues(alpha: 0.5)),
                                const SizedBox(height: 16),
                                Text(food ? 'No restaurants found' : 'No shops found', style: ts(16, w: w8)),
                                Text('Try a different search or category', style: ts(13, color: BColors.s500)),
                              ],
                            ),
                          )
                        : GridView.count(
                            crossAxisCount: 2,
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                            childAspectRatio: 0.86,
                            padding: EdgeInsets.zero,
                            children: [for (final r in list) _RestaurantCard(r)],
                          ),
                  ),
                  const SizedBox(height: 110),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shop photo, or its color and icon when it has no photo yet.
class ShopCover extends StatelessWidget {
  final Restaurant r;
  final double iconSize;
  const ShopCover(this.r, {super.key, this.iconSize = 32});
  @override
  Widget build(BuildContext context) => r.photo != null
      ? Image.asset(r.photo!, fit: BoxFit.cover)
      : Container(
          color: r.tint,
          alignment: Alignment.center,
          child: Icon(r.icon, size: iconSize, color: (r.kind == ShopKind.pasalubong ? BColors.orangeText : BColors.green).withValues(alpha: 0.6)),
        );
}

class _RestaurantCard extends StatelessWidget {
  final Restaurant r;
  const _RestaurantCard(this.r);
  @override
  Widget build(BuildContext context) => Box(
    onTap: () => Navigator.of(context).push(instant(RestaurantPage(r))),
    padding: EdgeInsets.zero,
    border: null,
    shadow: const [BoxShadow(color: Color(0x0F000000), blurRadius: 8, offset: Offset(0, 2))],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          child: SizedBox(
            height: 110,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ShopCover(r, iconSize: 32),
                Positioned(
                  top: 8,
                  right: 8,
                  child: Chip2(r.open ? 'OPEN' : 'CLOSED', bg: r.open ? BColors.okBg : BColors.s100, fg: r.open ? BColors.okText : BColors.s500, size: 10, radius: 6),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(r.name, style: ts(13, w: w8), maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 3),
              Text(r.cuisine, style: ts(11, color: BColors.s500), maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 4),
              Row(
                children: [
                  fa(FA.solidStar, size: 10, color: BColors.amber),
                  const SizedBox(width: 4),
                  Text('${r.rating} (${r.reviews})', style: ts(11, w: w7, color: BColors.s600)),
                  const SizedBox(width: 6),
                  Expanded(child: Text(r.eta, style: ts(11, color: BColors.s400), maxLines: 1, overflow: TextOverflow.ellipsis)),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// React RestaurantPage: hero, info, sticky category tabs, item rows, View Cart bar.
class RestaurantPage extends StatefulWidget {
  final Restaurant r;
  const RestaurantPage(this.r, {super.key});
  @override
  State<RestaurantPage> createState() => _RestaurantPageState();
}

class _RestaurantPageState extends State<RestaurantPage> {
  int tab = 0;

  Future<void> _add(MenuItem m) async {
    if (cart.restaurant != null && cart.restaurant!.id != widget.r.id && cart.count > 0) {
      final ok = await showModalBottomSheet<bool>(
        context: context,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        builder: (c) => Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Start a new cart?', style: ts(18, w: w9)),
              const SizedBox(height: 8),
              Text(
                'Your cart has items from ${cart.restaurant!.name}. Adding this will clear your current cart.',
                textAlign: TextAlign.center,
                style: ts(13, color: BColors.s500, h: 1.5),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(c, false),
                      style: OutlinedButton.styleFrom(foregroundColor: BColors.s600, minimumSize: const Size.fromHeight(48)),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: GreenButton('Clear & Add', height: 48, color: BColors.green, onTap: () => Navigator.pop(c, true))),
                ],
              ),
            ],
          ),
        ),
      );
      if (ok != true) return;
      cart.clear();
    }
    cart.add(widget.r, m);
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.r;
    final cats = <String>[];
    for (final m in r.menu) {
      if (!cats.contains(m.category)) cats.add(m.category);
    }
    final items = r.menu.where((m) => m.category == cats[tab]).toList();
    return cShell(
      context,
      active: 1,
      hideNav: true,
      child: ListenableBuilder(
        listenable: cart,
        builder: (context, _) => Stack(
          children: [
            ListView(
              padding: EdgeInsets.zero,
              children: [
                SizedBox(
                  height: 200,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ShopCover(r, iconSize: 48),
                      const Positioned(top: 16, left: 16, child: BackBtn(dark: true)),
                      if (cart.count > 0)
                        Positioned(
                          top: 16,
                          right: 16,
                          child: GestureDetector(
                            onTap: () => Navigator.of(context).push(instant(const CartPage())),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                              decoration: BoxDecoration(color: BColors.orangeText, borderRadius: BorderRadius.circular(10)),
                              child: Row(
                                children: [
                                  fa(FA.bagShopping, size: 13, color: Colors.white),
                                  const SizedBox(width: 6),
                                  Text('${cart.count}', style: ts(13, w: w8, color: Colors.white)),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.name, style: ts(18, w: w9)),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Text(r.cuisine, style: ts(12, color: BColors.s500)),
                          Text('  •  ', style: ts(10, color: BColors.s300)),
                          Flexible(child: Text(r.street, style: ts(12, color: BColors.s500), overflow: TextOverflow.ellipsis)),
                          const SizedBox(width: 8),
                          Chip2(r.open ? 'OPEN' : 'CLOSED', bg: r.open ? BColors.okBg : BColors.s100, fg: r.open ? BColors.okText : BColors.s500, radius: 6),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(r.blurb, style: ts(13, color: BColors.s600)),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          fa(FA.solidStar, size: 12, color: BColors.amber),
                          const SizedBox(width: 6),
                          Text('${r.rating} · ${r.reviews} reviews · ${(r.recommend * 100).round()}% recommend', style: ts(12, color: BColors.s500)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          fa(FA.motorcycle, size: 12, color: BColors.green),
                          const SizedBox(width: 6),
                          Text('From ${peso(FareConfig.baseFee)} delivery · ${r.eta}', style: ts(12, color: BColors.s500)),
                        ],
                      ),
                    ],
                  ),
                ),
                UnderTabs(cats, tab, (i) => setState(() => tab = i)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
                  child: Eyebrow(cats[tab]),
                ),
                for (final m in items) _itemRow(m),
                SizedBox(height: cart.count > 0 ? 100 : 30),
              ],
            ),
            if (cart.count > 0 && cart.restaurant?.id == r.id)
              Positioned(
                left: 16,
                right: 16,
                bottom: 16,
                child: GestureDetector(
                  onTap: () => Navigator.of(context).push(instant(const CartPage())),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    decoration: BoxDecoration(
                      color: BColors.green,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [BoxShadow(color: BColors.green.withValues(alpha: 0.35), blurRadius: 20, offset: const Offset(0, 6))],
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(color: const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(8)),
                          child: Text('${cart.count}', style: ts(13, w: w8, color: Colors.white)),
                        ),
                        Expanded(
                          child: Text('View Cart', textAlign: TextAlign.center, style: ts(15, w: w8, color: Colors.white)),
                        ),
                        Text(peso(cart.subtotal), style: ts(15, w: w8, color: Colors.white)),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _itemRow(MenuItem m) {
    final q = cart.restaurant?.id == widget.r.id ? cart.qtyOf(m) : 0;
    return Opacity(
      opacity: m.available ? 1 : 0.5,
      child: Container(
        margin: const EdgeInsets.only(bottom: 1),
        color: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(m.name, style: ts(14, w: w8)),
                  const SizedBox(height: 3),
                  Text(m.desc, style: ts(12, color: BColors.s500)),
                  const SizedBox(height: 6),
                  Text(peso(m.price), style: ts(14, w: w8, color: BColors.green)),
                ],
              ),
            ),
            if (!m.available)
              Text('Unavailable', style: ts(11, w: w7, color: BColors.s400))
            else if (q == 0)
              _qBtn(FA.plus, true, () => _add(m))
            else
              Row(
                children: [
                  _qBtn(FA.minus, false, () => cart.dec(m)),
                  SizedBox(
                    width: 28,
                    child: Text('$q', textAlign: TextAlign.center, style: ts(14, w: w8)),
                  ),
                  _qBtn(FA.plus, true, () => _add(m)),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

Widget _qBtn(FaIconData icon, bool filled, VoidCallback onTap, {Color? color}) => GestureDetector(
  onTap: onTap,
  child: MouseRegion(
    cursor: SystemMouseCursors.click,
    child: Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: filled ? BColors.green : Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color ?? BColors.green, width: 1.5),
      ),
      child: fa(icon, size: 11, color: filled ? Colors.white : (color ?? BColors.green)),
    ),
  ),
);

/// React CartPage: items, delivery address, special instructions, order summary.
class CartPage extends StatefulWidget {
  const CartPage({super.key});
  @override
  State<CartPage> createState() => _CartPageState();
}

class _CartPageState extends State<CartPage> {
  void _pickAddress() async {
    final a = await showModalBottomSheet<SavedAddress>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (c) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Delivery Address', style: ts(16, w: w9)),
            const SizedBox(height: 12),
            for (final a in addresses)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _addrBox(a, a == cart.address, onTap: () => Navigator.pop(c, a)),
              ),
          ],
        ),
      ),
    );
    if (a != null) cart.setAddress(a);
  }

  @override
  Widget build(BuildContext context) {
    return cShell(
      context,
      active: 1,
      hideNav: true,
      child: ListenableBuilder(
        listenable: cart,
        builder: (context, _) {
          final r = cart.restaurant;
          if (r == null) {
            return Column(
              children: [
                const PageHead('Your Order'),
                Expanded(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconTile(FA.bagShopping, size: 72, iconSize: 28, radius: 20, color: BColors.green.withValues(alpha: 0.5)),
                        const SizedBox(height: 16),
                        Text('Your cart is empty', style: ts(16, w: w8)),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: 200,
                          child: GreenButton('Browse Food', height: 44, color: BColors.green, onTap: () => Navigator.of(context).pushReplacement(instant(const FoodPage()))),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          }
          final route = RoadNet.I.routes(r.location, cart.address.pin).first;
          final fee = FareConfig.deliveryFee(route.km);
          final total = cart.subtotal + fee;
          return Column(
            children: [
              PageHead('Your Order', sub: r.name),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    _card(
                      'Items',
                      null,
                      Column(
                        children: [
                          for (final l in cart.lines)
                            Container(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: const BoxDecoration(border: Border(top: BorderSide(color: BColors.s100))),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(l.item.name, style: ts(13, w: w7)),
                                        Text('${peso(l.item.price)} each', style: ts(11, color: BColors.s400)),
                                      ],
                                    ),
                                  ),
                                  l.qty == 1
                                      ? _qBtn(FA.trash, false, () => cart.dec(l.item), color: BColors.red)
                                      : _qBtn(FA.minus, false, () => cart.dec(l.item)),
                                  SizedBox(
                                    width: 28,
                                    child: Text('${l.qty}', textAlign: TextAlign.center, style: ts(13, w: w8)),
                                  ),
                                  _qBtn(FA.plus, true, () => cart.add(r, l.item)),
                                  SizedBox(
                                    width: 64,
                                    child: Text(peso(l.qty * l.item.price), textAlign: TextAlign.right, style: ts(13, w: w8, color: BColors.green)),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    _card(
                      'Delivery Address',
                      FA.locationDot,
                      Column(
                        children: [
                          _addrBox(cart.address, true, change: _pickAddress),
                          const SizedBox(height: 10),
                          const Field(hint: 'Additional delivery notes (optional)'),
                        ],
                      ),
                    ),
                    _card('Special Instructions', null, const Field(hint: 'Any special requests for your order...', lines: 3)),
                    _card(
                      'If an item is not available',
                      FA.circleQuestion,
                      Column(children: [for (final v in IfUnavailable.values) _unavailOption(v)]),
                    ),
                    _card(
                      'Order Summary',
                      null,
                      Column(
                        children: [
                          KV('Subtotal', peso(cart.subtotal)),
                          KV('Delivery fee', peso(fee)),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Row(
                              children: [
                                fa(FA.route, size: 10, color: BColors.s400),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Road route ${route.km.toStringAsFixed(1)} km. Rider confirms the route before pickup.',
                                    style: ts(11, color: BColors.s400),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          KV('Payment', 'Cash on delivery'),
                          const Padding(padding: EdgeInsets.symmetric(vertical: 6), child: Divider(height: 1, color: BColors.s100)),
                          KV('Total', peso(total), bold: true),
                          if (settingsOf(r).isLarge(cart.subtotal)) _depositNote(r, cart.subtotal),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    GreenButton(
                      'Place Order · ${peso(total)}',
                      color: BColors.green,
                      onTap: () {
                        final prefix = r.kind == ShopKind.pasalubong ? 'BYP' : 'BYH';
                        final o = makeOrder('$prefix-${24100 + pastOrders.length}', 'You', r, cart.address, [for (final l in cart.lines) CartLine(l.item, l.qty)], 0, OrderStatus.pending)
                          ..ifUnavailable = cart.ifUnavailable;
                        applyLargeOrderRule(o);
                        cart.clear();
                        activeOrder.start(o);
                        // Large cash order: the shop's deposit request goes to the order chat at once.
                        if (o.deposit > 0) chatHub.requestDeposit(o);
                        Navigator.of(context).pushReplacement(instant(OrderConfirmPage(o)));
                      },
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _depositNote(Restaurant r, double sub) {
    final s = settingsOf(r);
    final dep = s.depositFor(sub);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: const Color(0xFFFFF7ED), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFFED7AA))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              fa(FA.triangleExclamation, size: 12, color: BColors.orangeText),
              const SizedBox(width: 6),
              Expanded(child: Text('Large order: deposit needed', style: ts(13, w: w8, color: const Color(0xFF9A3412)))),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${r.name} asks a ${s.depositText} deposit (${peso(dep)}) on orders from ${peso(s.largeOrderAmount)}. '
            'Pay it to the shop QR in the order chat within $depositCancelAfter minutes. It is taken off your cash at delivery.',
            style: ts(12, color: const Color(0xFF9A3412), h: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _card(String title, FaIconData? icon, Widget child) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Box(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[fa(icon, size: 12, color: BColors.green), const SizedBox(width: 6)],
              Text(title, style: ts(13, w: w8)),
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    ),
  );

  /// Tick box: what the shop should do if it is out of an item.
  Widget _unavailOption(IfUnavailable v) {
    final on = cart.ifUnavailable == v;
    return GestureDetector(
      onTap: () => cart.setIfUnavailable(v),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: on ? BColors.mint : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: on ? BColors.green : BColors.s200, width: 1.5),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 20,
                height: 20,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: on ? BColors.green : Colors.white,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: on ? BColors.green : BColors.s300, width: 1.5),
                ),
                child: on ? fa(FA.check, size: 11, color: Colors.white) : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(v.label, style: ts(13, w: w8)),
                    const SizedBox(height: 2),
                    Text(v.sub, style: ts(11, color: BColors.s500, h: 1.4)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _addrBox(SavedAddress a, bool sel, {VoidCallback? change, VoidCallback? onTap}) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: sel ? BColors.green.withValues(alpha: 0.04) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: sel ? BColors.green : BColors.s200, width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: fa(FA.locationDot, size: 13, color: BColors.green)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(a.label, style: ts(13, w: w8)),
                Text(a.line, style: ts(11, color: BColors.s500)),
              ],
            ),
          ),
          if (change != null)
            GestureDetector(
              onTap: change,
              child: Text('Change', style: ts(12, w: w8, color: BColors.green)),
            ),
        ],
      ),
    ),
  );
}

/// React OrderConfirmPage.
class OrderConfirmPage extends StatelessWidget {
  final Order o;
  const OrderConfirmPage(this.o, {super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: BColors.s50,
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 90,
                height: 90,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: BColors.green.withValues(alpha: 0.08), shape: BoxShape.circle),
                child: fa(FA.solidCircleCheck, size: 48, color: BColors.green),
              ),
              const SizedBox(height: 20),
              Text(o.isParcel ? 'Booking Placed!' : 'Order Placed!', style: ts(22, w: w9)),
              const SizedBox(height: 8),
              Text(
                o.isParcel
                    ? 'We are finding a rider near ${o.parcel!.pickup.label}. You will get a notice when one is on the way.'
                    : 'Your order from ${o.restaurant.name} is being confirmed by the ${o.kind.seller}.',
                textAlign: TextAlign.center,
                style: ts(14, color: BColors.s500, h: 1.6),
              ),
              const SizedBox(height: 24),
              Box(
                radius: 14,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Order ID', style: ts(12, color: BColors.s400)),
                    const SizedBox(height: 4),
                    Text(o.code, style: const TextStyle(fontFamily: 'monospace', fontSize: 13, fontWeight: FontWeight.w800, color: BColors.s900)),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(child: Text('Total (cash)', style: ts(13, color: BColors.s500))),
                        Text(peso(o.total), style: ts(13, w: w8, color: BColors.green)),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              GreenButton('Track Order', color: BColors.green, onTap: () => Navigator.of(context).pushReplacement(instant(TrackingPage(o)))),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pushReplacement(instant(servicePage(o.kind))),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: BColors.s500,
                    minimumSize: const Size.fromHeight(50),
                    side: const BorderSide(color: BColors.s200, width: 1.5),
                  ),
                  child: Text('Back to ${o.kind.label}'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
