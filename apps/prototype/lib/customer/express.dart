import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/mock.dart';
import '../geo/roads.dart';
import '../widgets/map_view.dart';
import '../widgets/ui.dart';
import 'customer_app.dart';
import 'food.dart';
import 'tracking.dart';

const _items = ['Documents', 'Food', 'Clothes', 'Gadget', 'Groceries', 'Other'];

/// Express: book a same-day parcel delivery inside Calapan. Cash only.
class ExpressPage extends StatefulWidget {
  const ExpressPage({super.key});
  @override
  State<ExpressPage> createState() => _ExpressPageState();
}

class _ExpressPageState extends State<ExpressPage> {
  SavedAddress pickup = homeAddress;
  SavedAddress dropoff = expressPlaces[1];
  ParcelSize size = ParcelSize.small;
  int item = 0;
  bool recipientPays = false;
  final name = TextEditingController();
  final phone = TextEditingController();
  final note = TextEditingController();

  List<SavedAddress> get _places => [...addresses, ...expressPlaces];

  @override
  void initState() {
    super.initState();
    name.addListener(() => setState(() {}));
    phone.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> _pick(bool isPickup) async {
    final a = await showModalBottomSheet<SavedAddress>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(isPickup ? 'Pick up from' : 'Deliver to', style: ts(16, w: w9)),
              const SizedBox(height: 12),
              for (final a in _places)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _place(a, a == (isPickup ? pickup : dropoff), onTap: () => Navigator.pop(c, a)),
                ),
            ],
          ),
        ),
      ),
    );
    if (a != null) setState(() => isPickup ? pickup = a : dropoff = a);
  }

  @override
  Widget build(BuildContext context) {
    final same = pickup == dropoff;
    final route = same ? null : RoadNet.I.routes(pickup.pin, dropoff.pin).first;
    final base = route == null ? 0.0 : FareConfig.deliveryFee(route.km);
    final sizeFee = FareConfig.parcelSizeFee[size.index];
    final total = base + sizeFee;
    final phoneOk = phone.text.replaceAll(RegExp(r'\D'), '').length >= 10;
    final ready = !same && name.text.trim().isNotEmpty && phoneOk;
    return cShell(
      context,
      active: 1,
      hideNav: true,
      child: Column(
        children: [
          Container(
            color: BColors.green,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
            child: Row(
              children: [
                BackBtn(dark: true, onTap: () => Navigator.maybePop(context)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Express Delivery', style: ts(20, w: w9, color: Colors.white)),
                      Text('Send a parcel anywhere in Calapan, same day', style: ts(12, color: const Color(0xB3FFFFFF))),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                _card(
                  'Route',
                  FA.route,
                  Column(
                    children: [
                      _stop(FA.solidCircleDot, BColors.green, 'PICK UP', pickup, () => _pick(true)),
                      Row(
                        children: [
                          const SizedBox(width: 14),
                          Container(width: 2, height: 18, color: BColors.s200),
                          const Spacer(),
                          GestureDetector(
                            onTap: () => setState(() {
                              final t = pickup;
                              pickup = dropoff;
                              dropoff = t;
                            }),
                            child: Row(
                              children: [
                                fa(FA.rightLeft, size: 10, color: BColors.green),
                                const SizedBox(width: 4),
                                Text('Swap', style: ts(11, w: w8, color: BColors.green)),
                              ],
                            ),
                          ),
                        ],
                      ),
                      _stop(FA.locationDot, BColors.orangeText, 'DROP OFF', dropoff, () => _pick(false)),
                      if (route != null) ...[
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: SizedBox(
                            height: 150,
                            child: ByaheMap(
                              fit: route.points,
                              routes: [route],
                              interactive: false,
                              padding: const EdgeInsets.all(28),
                              pins: [
                                MapPin(pickup.pin, Icons.inventory_2, BColors.green),
                                MapPin(dropoff.pin, Icons.location_on, BColors.orangeDeep),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            fa(FA.route, size: 10, color: BColors.s400),
                            const SizedBox(width: 6),
                            Text('Road route ${route.km.toStringAsFixed(1)} km · about ${route.minutes} min', style: ts(11, color: BColors.s400)),
                          ],
                        ),
                      ] else
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text('Pick-up and drop-off are the same place.', style: ts(12, w: w7, color: BColors.red)),
                        ),
                    ],
                  ),
                ),
                _card(
                  'Parcel Size',
                  FA.box,
                  Column(
                    children: [
                      for (final s in ParcelSize.values)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _choice(
                            s == size,
                            () => setState(() => size = s),
                            [FA.solidEnvelope, FA.box, FA.boxesStacked][s.index],
                            s.label,
                            s.hint,
                            FareConfig.parcelSizeFee[s.index] == 0 ? 'Included' : '+${peso(FareConfig.parcelSizeFee[s.index])}',
                          ),
                        ),
                    ],
                  ),
                ),
                _card(
                  'What are you sending?',
                  FA.tag,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (var i = 0; i < _items.length; i++)
                            GestureDetector(
                              onTap: () => setState(() => item = i),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                decoration: BoxDecoration(
                                  color: i == item ? BColors.green : Colors.white,
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(color: i == item ? BColors.green : BColors.s200, width: 1.5),
                                ),
                                child: Text(_items[i], style: ts(12, w: w7, color: i == item ? Colors.white : BColors.s600)),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Field(hint: 'Note for the rider (optional), e.g. fragile, call when near', controller: note, lines: 2),
                      const SizedBox(height: 8),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(padding: const EdgeInsets.only(top: 2), child: fa(FA.circleInfo, size: 11, color: BColors.s400)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'No cash, jewelry, live animals, or illegal items. Riders may check the parcel at pickup.',
                              style: ts(11, color: BColors.s400, h: 1.4),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                _card(
                  'Recipient',
                  FA.solidUser,
                  Column(
                    children: [
                      Field(hint: 'Recipient name', controller: name),
                      const SizedBox(height: 8),
                      Field(hint: 'Mobile number (09xx xxx xxxx)', controller: phone),
                      if (phone.text.isNotEmpty && !phoneOk)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text('Enter an 11-digit mobile number', style: ts(11, w: w7, color: BColors.red)),
                          ),
                        ),
                    ],
                  ),
                ),
                _card(
                  'Who pays? (cash)',
                  FA.moneyBillWave,
                  Column(
                    children: [
                      _choice(!recipientPays, () => setState(() => recipientPays = false), FA.handHoldingDollar, 'I pay at pickup', 'Hand the cash to the rider', null),
                      const SizedBox(height: 8),
                      _choice(recipientPays, () => setState(() => recipientPays = true), FA.peopleArrows, 'Recipient pays on delivery', 'Rider collects cash at drop-off', null),
                    ],
                  ),
                ),
                _card(
                  'Summary',
                  null,
                  Column(
                    children: [
                      KV('Delivery fee${route == null ? '' : ' (${route.km.toStringAsFixed(1)} km)'}', peso(base)),
                      KV('${size.label} parcel', sizeFee == 0 ? 'Included' : peso(sizeFee)),
                      KV('Payment', recipientPays ? 'Cash from recipient' : 'Cash at pickup'),
                      const Padding(padding: EdgeInsets.symmetric(vertical: 6), child: Divider(height: 1, color: BColors.s100)),
                      KV('Total', peso(total), bold: true),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                GreenButton(
                  ready ? 'Book Express · ${peso(total)}' : 'Fill in the recipient to book',
                  color: BColors.green,
                  onTap: !ready
                      ? null
                      : () {
                          final p = ParcelDetails(
                            pickup,
                            size,
                            _items[item],
                            name.text.trim(),
                            phone.text.trim(),
                            recipientPays: recipientPays,
                            note: note.text.trim(),
                          );
                          final o = makeParcelOrder('BYX-${24100 + pastOrders.length}', 'You', p, dropoff, 0, OrderStatus.pending);
                          activeOrder.start(o);
                          Navigator.of(context).pushReplacement(instant(OrderConfirmPage(o)));
                        },
                ),
                const SizedBox(height: 24),
              ],
            ),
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

  Widget _stop(FaIconData icon, Color c, String label, SavedAddress a, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Row(
        children: [
          IconTile(icon, color: c, size: 30, iconSize: 12, radius: 9),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: ts(10, w: w8, color: BColors.s400, ls: 0.5)),
                Text(a.label, style: ts(13, w: w8)),
                Text(a.line, style: ts(11, color: BColors.s500), maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          Text('Change', style: ts(12, w: w8, color: BColors.green)),
        ],
      ),
    ),
  );

  Widget _place(SavedAddress a, bool sel, {VoidCallback? onTap}) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: sel ? BColors.green.withValues(alpha: 0.04) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: sel ? BColors.green : BColors.s200, width: 1.5),
      ),
      child: Row(
        children: [
          fa(addresses.contains(a) ? (a.label == 'Home' ? FA.solidHouse : FA.briefcase) : FA.locationDot, size: 13, color: BColors.green),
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
        ],
      ),
    ),
  );

  Widget _choice(bool sel, VoidCallback onTap, FaIconData icon, String title, String sub, String? trailing) => GestureDetector(
    onTap: onTap,
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: sel ? BColors.green.withValues(alpha: 0.04) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: sel ? BColors.green : BColors.s200, width: 1.5),
        ),
        child: Row(
          children: [
            IconTile(icon, size: 34, iconSize: 13, color: sel ? BColors.green : BColors.s500, bg: sel ? null : BColors.s100),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: ts(13, w: w8)),
                  Text(sub, style: ts(11, color: BColors.s500)),
                ],
              ),
            ),
            if (trailing != null) Text(trailing, style: ts(12, w: w8, color: sel ? BColors.green : BColors.s500)),
            const SizedBox(width: 6),
            fa(sel ? FA.solidCircleCheck : FA.circle, size: 16, color: sel ? BColors.green : BColors.s300),
          ],
        ),
      ),
    ),
  );
}
