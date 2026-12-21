import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/mock.dart';
import '../geo/geo.dart';
import '../geo/roads.dart';
import '../widgets/map_view.dart';
import '../widgets/ui.dart';
import 'customer_app.dart';
import 'tracking.dart';

/// Parcel sizes. The add-on goes on top of the road-route fee.
const parcelSizes = [
  ('Small', 'Up to 5 kg', 0.0, FA.envelope),
  ('Medium', 'Up to 10 kg', 20.0, FA.boxOpen),
  ('Large', 'Up to 20 kg', 50.0, FA.weightHanging),
];

/// Express (parcel) booking. The fee uses the ROAD route km (same formula as
/// food delivery), not the straight line. The rider confirms the route later.
class ExpressPage extends StatefulWidget {
  const ExpressPage({super.key});
  @override
  State<ExpressPage> createState() => _ExpressPageState();
}

class _ExpressPageState extends State<ExpressPage> {
  SavedAddress pickup = expressPlaces[0];
  SavedAddress dropoff = expressPlaces[2];
  int size = 0;
  bool senderPays = true;
  final desc = TextEditingController(text: 'Documents');
  final name = TextEditingController(text: 'Lito Ramos');
  final phone = TextEditingController(text: '0917 555 0101');

  Future<void> _pick(bool isPickup) async {
    final cur = isPickup ? pickup : dropoff;
    final a = await showModalBottomSheet<SavedAddress>(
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
            Text(
              isPickup ? 'Pickup point' : 'Drop-off point',
              style: ts(16, w: w9),
            ),
            const SizedBox(height: 12),
            for (final a in expressPlaces)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Box(
                  onTap: () => Navigator.pop(c, a),
                  padding: const EdgeInsets.all(12),
                  shadow: const [],
                  border: a == cur ? BColors.green : BColors.s200,
                  child: Row(
                    children: [
                      fa(
                        FA.locationDot,
                        size: 14,
                        color: a == cur ? BColors.green : BColors.s400,
                      ),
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
              ),
          ],
        ),
      ),
    );
    if (a == null) return;
    setState(() => isPickup ? pickup = a : dropoff = a);
  }

  @override
  Widget build(BuildContext context) {
    final same = pickup == dropoff;
    final route = same ? null : RoadNet.I.routes(pickup.pin, dropoff.pin).first;
    final km = route?.km ?? 0;
    final base = route == null ? 0.0 : FareConfig.deliveryFee(km);
    final add = parcelSizes[size].$3;
    final total = base + add;
    final straight = straightMeters(pickup.pin, dropoff.pin) / 1000;
    return cShell(
      context,
      active: 3,
      child: Column(
        children: [
          Container(
            width: double.infinity,
            color: BColors.green,
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Express Delivery',
                  style: ts(20, w: w9, color: Colors.white),
                ),
                Text(
                  'Send a parcel anywhere in Calapan',
                  style: ts(12, color: const Color(0xB3FFFFFF)),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Box(
                  border: null,
                  child: Column(
                    children: [
                      _point(
                        FA.boxOpen,
                        BColors.orangeText,
                        'PICKUP',
                        pickup,
                        () => _pick(true),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(left: 15),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            width: 2,
                            height: 18,
                            color: BColors.s200,
                          ),
                        ),
                      ),
                      _point(
                        FA.locationDot,
                        BColors.green,
                        'DROP-OFF',
                        dropoff,
                        () => _pick(false),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (route != null)
                  Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: BColors.s100),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          height: 180,
                          child: ByaheMap(
                            key: ValueKey('${pickup.label}>${dropoff.label}'),
                            padding: const EdgeInsets.all(28),
                            fit: route.points,
                            routes: [route],
                            interactive: false,
                            hexes: [
                              HexLayerData(
                                hexGrid.cellsAlong(route.points),
                                BColors.green.withValues(alpha: 0.12),
                                BColors.green.withValues(alpha: 0.45),
                              ),
                            ],
                            pins: [
                              MapPin(
                                pickup.pin,
                                Icons.inventory_2,
                                BColors.orangeDeep,
                              ),
                              MapPin(
                                dropoff.pin,
                                Icons.location_on,
                                BColors.green,
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                          child: Row(
                            children: [
                              fa(FA.route, size: 10, color: BColors.s400),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Road route ${km.toStringAsFixed(2)} km (straight line ${straight.toStringAsFixed(2)} km). Fee uses the cheapest road route.',
                                  style: ts(11, color: BColors.s400),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Box(
                    color: const Color(0xFFFFF7ED),
                    border: const Color(0xFFFED7AA),
                    shadow: const [],
                    child: Text(
                      'Pickup and drop-off are the same place. Choose another drop-off.',
                      style: ts(13, color: const Color(0xFF9A3412)),
                    ),
                  ),
                const SizedBox(height: 16),
                const Eyebrow('Parcel size'),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (var i = 0; i < parcelSizes.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(child: _sizeCard(i)),
                    ],
                  ],
                ),
                const SizedBox(height: 16),
                Field(
                  label: 'What are you sending?',
                  hint: 'e.g. documents, clothes, a cake',
                  controller: desc,
                ),
                const SizedBox(height: 12),
                Field(
                  label: 'Recipient name',
                  hint: 'Full name',
                  controller: name,
                ),
                const SizedBox(height: 12),
                Field(
                  label: 'Recipient phone',
                  hint: '09XX XXX XXXX',
                  controller: phone,
                ),
                const SizedBox(height: 16),
                const Eyebrow('Who pays the cash?'),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _payer(
                        'Sender (me)',
                        senderPays,
                        () => setState(() => senderPays = true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _payer(
                        'Recipient',
                        !senderPays,
                        () => setState(() => senderPays = false),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Box(
                  border: null,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Fare Summary', style: ts(14, w: w8)),
                      const SizedBox(height: 8),
                      KV(
                        'Delivery fee (${km.toStringAsFixed(1)} km road)',
                        peso(base),
                      ),
                      KV('Size add-on (${parcelSizes[size].$1})', peso(add)),
                      KV(
                        'Payment',
                        'Cash · ${senderPays ? 'sender' : 'recipient'}',
                      ),
                      const Divider(height: 16, color: BColors.s100),
                      KV('Total', peso(total), bold: true),
                      const SizedBox(height: 4),
                      Text(
                        '${peso(FareConfig.baseFee)} covers the first ${FareConfig.baseKm.toStringAsFixed(0)} km, then ${peso(FareConfig.perKm)} per road km.',
                        style: ts(11, color: BColors.s400),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                GreenButton(
                  'Book Express · ${peso(total)}',
                  color: route == null ? BColors.s300 : BColors.green,
                  icon: FA.truckFast,
                  onTap: route == null
                      ? null
                      : () {
                          final info = ParcelInfo(
                            pickup,
                            parcelSizes[size].$1,
                            add,
                            desc.text.trim().isEmpty
                                ? 'Parcel'
                                : desc.text.trim(),
                            name.text.trim().isEmpty
                                ? 'Recipient'
                                : name.text.trim(),
                            phone.text.trim(),
                            senderPays ? 'Sender' : 'Recipient',
                          );
                          final o = makeParcel(
                            'EXP-${5100 + pastOrders.length}',
                            info,
                            dropoff,
                            route,
                            total,
                          );
                          activeOrder.start(o);
                          Navigator.of(context)
                              .pushReplacement(instant(TrackingPage(o)));
                        },
                ),
                const SizedBox(height: 110),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _point(
    FaIconData icon,
    Color c,
    String tag,
    SavedAddress a,
    VoidCallback onTap,
  ) => GestureDetector(
    onTap: onTap,
    child: Row(
      children: [
        IconTile(icon, size: 32, iconSize: 13, radius: 16, color: c),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tag,
                style: ts(10, w: w8, color: BColors.s400, ls: 0.6),
              ),
              Text(a.label, style: ts(14, w: w8)),
              Text(
                a.line,
                style: ts(11, color: BColors.s500),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        Text(
          'Change',
          style: ts(12, w: w8, color: BColors.green),
        ),
      ],
    ),
  );

  Widget _sizeCard(int i) {
    final s = parcelSizes[i];
    final on = i == size;
    return GestureDetector(
      onTap: () => setState(() => size = i),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: on ? BColors.mint : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: on ? BColors.green : BColors.s200,
            width: 1.5,
          ),
        ),
        child: Column(
          children: [
            fa(s.$4, size: 18, color: on ? BColors.green : BColors.s400),
            const SizedBox(height: 6),
            Text(s.$1, style: ts(13, w: w8)),
            Text(
              s.$2,
              style: ts(10, color: BColors.s500),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              s.$3 == 0 ? 'No add-on' : '+${peso(s.$3)}',
              style: ts(11, w: w7, color: on ? BColors.green : BColors.s600),
            ),
          ],
        ),
      ),
    );
  }

  Widget _payer(String label, bool on, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: Container(
      height: 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: on ? BColors.mint : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: on ? BColors.green : BColors.s200,
          width: 1.5,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          fa(
            FA.moneyBillWave,
            size: 13,
            color: on ? BColors.green : BColors.s400,
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: ts(13, w: w7, color: on ? BColors.green : BColors.s600),
          ),
        ],
      ),
    ),
  );
}
