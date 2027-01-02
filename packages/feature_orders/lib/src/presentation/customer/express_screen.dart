import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_maps/byahe_maps.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/presentation/customer/cod_gate.dart';
import 'package:feature_orders/src/presentation/order_routes.dart';
import 'package:feature_orders/src/presentation/service_status.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Express parcel booking: pins, size add-on, payer, recipient (cash only).
class ExpressScreen extends ConsumerStatefulWidget {
  const ExpressScreen({
    this.locationSource = const DeviceLocationSource(),
    super.key,
  });

  /// Device location for "Use my current location". Tests pass a fake.
  final LocationSource locationSource;

  @override
  ConsumerState<ExpressScreen> createState() => _ExpressScreenState();
}

class _ExpressScreenState extends ConsumerState<ExpressScreen> {
  final _form = GlobalKey<FormState>();
  final _pickupText = TextEditingController();
  final _dropoffText = TextEditingController();
  final _landmark = TextEditingController();
  final _what = TextEditingController();
  final _senderName = TextEditingController();
  final _senderPhone = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _note = TextEditingController();
  LatLng? _pickup;
  LatLng? _dropoff;
  // Barangay and city of each pin. Always sent with the typed street, so the
  // address on the order can never be in another barangay than the pin.
  String? _pickupArea;
  String? _dropoffArea;
  PinAddress? _pickupFound;
  PinAddress? _dropoffFound;
  ParcelSize _size = ParcelSize.small;
  ExpressPayer _payer = ExpressPayer.sender;
  FeeQuote? _quote;
  Object? _quoteError;
  bool _quoting = false;
  IdempotencyKey _key = IdempotencyKey.generate();

  @override
  void dispose() {
    for (final c in [
      _pickupText,
      _dropoffText,
      _landmark,
      _what,
      _senderName,
      _senderPhone,
      _name,
      _phone,
      _note,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _requote() async {
    final p = _pickup;
    final d = _dropoff;
    if (p == null || d == null) return;
    setState(() {
      _quoting = true;
      _quote = null;
      _quoteError = null;
    });
    try {
      final q = await ref
          .read(quoteRepositoryProvider)
          .create(
            service: ServiceKind.express,
            pickup: (lat: p.latitude, lng: p.longitude),
            dropoff: (lat: d.latitude, lng: d.longitude),
            size: _size,
          );
      if (mounted) {
        setState(() {
          _quote = q;
          _key = IdempotencyKey.generate();
        });
      }
    } on Object catch (e) {
      if (mounted) setState(() => _quoteError = e);
    } finally {
      if (mounted) setState(() => _quoting = false);
    }
  }

  Future<void> _pick({required bool pickup}) async {
    List<SavedAddress> all;
    try {
      all = await ref.read(myAddressesProvider.future);
    } on Object catch (_) {
      all = const []; // Offline: the map pin still works.
    }
    if (!mounted) return;
    final saved = [
      for (final a in all)
        if (a.hasPin) a,
    ];
    // (null, false) = pin on the map; (null, true) = start at my location;
    // an address = use it.
    final choice = saved.isEmpty
        ? null
        : await showModalBottomSheet<(SavedAddress?, bool)>(
            context: context,
            backgroundColor: Colors.white,
            showDragHandle: true,
            builder: (sheet) => SafeArea(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  Text(
                    pickup ? 'Pick-up point' : 'Drop-off point',
                    style: bText(16, weight: FontWeight.w900),
                  ),
                  const SizedBox(height: 12),
                  for (final a in saved)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: ChoiceBox(
                        selected: false,
                        title: a.label.text,
                        subtitle: a.oneLine,
                        leading: const FaIcon(
                          FontAwesomeIcons.locationDot,
                          size: 14,
                          color: BColors.green,
                        ),
                        onTap: () => Navigator.pop(sheet, (a, false)),
                      ),
                    ),
                  ChoiceBox(
                    key: const Key('express-my-location'),
                    selected: false,
                    title: 'Use my current location',
                    subtitle: 'We find you, then you check the pin.',
                    leading: const Icon(
                      Icons.my_location_rounded,
                      size: 16,
                      color: BColors.green,
                    ),
                    onTap: () => Navigator.pop(sheet, (null, true)),
                  ),
                  const SizedBox(height: 8),
                  ChoiceBox(
                    key: const Key('express-pin-on-map'),
                    selected: false,
                    title: 'Pin a spot on the map',
                    subtitle: 'For a place that is not saved.',
                    leading: const FaIcon(
                      FontAwesomeIcons.mapPin,
                      size: 14,
                      color: BColors.orangeText,
                    ),
                    onTap: () => Navigator.pop(sheet, (null, false)),
                  ),
                ],
              ),
            ),
          );
    if (!mounted) return;
    if (saved.isNotEmpty && choice == null) return; // sheet dismissed
    final area = await ref.read(serviceAreaProvider.future);
    if (!mounted) return;
    final address = choice?.$1;
    final text = pickup ? _pickupText : _dropoffText;
    final hadPin = (pickup ? _pickup : _dropoff) != null;
    LatLng? at;
    PinAddress? found;
    String? place;
    if (address != null) {
      at = LatLng(address.lat!, address.lng!);
      if (area != null && !area.contains(at)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            key: const Key('express-address-outside'),
            content: Text(
              '"${address.label.text}" is outside our service area. '
              'Pick another address or pin a spot on the map.',
            ),
          ),
        );
        return;
      }
      text.text = address.street;
      place = '${address.barangayName}, ${address.cityName}';
      if (!pickup) _landmark.text = address.landmark ?? '';
    } else {
      at = await pickPinOnMap(
        context,
        ref,
        initial: pickup ? _pickup : _dropoff,
        title: pickup ? 'Pin the pick-up point' : 'Pin the drop-off point',
        startWithMyLocation: choice?.$2 ?? false,
        locationSource: widget.locationSource,
      );
      if (at == null || !mounted) return;
      try {
        found = await ref.read(pinAddressProvider)(at);
      } on Object catch (_) {
        // Offline: the person types the whole address.
      }
      if (!mounted) return;
      place = found?.area;
      // Text typed for an earlier pin describes another spot.
      if (hadPin || text.text.trim().isEmpty) {
        text.text = found?.streetLine ?? '';
        if (!pickup) {
          _landmark.text = found?.near == null ? '' : 'Near ${found!.near}';
        }
      }
    }
    setState(() {
      if (pickup) {
        _pickup = at;
        _pickupArea = place;
        _pickupFound = found;
      } else {
        _dropoff = at;
        _dropoffArea = place;
        _dropoffFound = found;
      }
    });
    await _requote();
  }

  Future<void> _book() async {
    if (!_form.currentState!.validate()) return;
    final quote = _quote;
    if (quote == null) return;
    if (quote.isExpired(DateTime.now())) {
      await _requote();
      if (mounted) {
        showFailure(
          context,
          const RejectedFailure('The fee was updated. Please check.'),
        );
      }
      return;
    }
    try {
      final placed = await ref
          .read(orderRepositoryProvider)
          .placeExpressOrder(
            key: _key,
            quoteId: quote.id,
            details: ExpressDetails(
              pickupText: _full(_pickupText, _pickupArea),
              dropoffText: _full(_dropoffText, _dropoffArea),
              dropoffLandmark: _landmark.text.trim(),
              parcelDescription: _what.text.trim(),
              payer: _payer,
              senderName: _senderName.text.trim().isEmpty
                  ? null
                  : _senderName.text.trim(),
              senderPhone: PhoneNumber.tryParse(_senderPhone.text)?.e164,
              recipientName: _name.text.trim(),
              recipientPhone: PhoneNumber.tryParse(_phone.text)!.e164,
              note: _note.text.trim(),
            ),
          );
      if (mounted) context.go(OrderPaths.order(placed.orderId));
    } on RejectedFailure catch (e) {
      if (!mounted) return;
      showFailure(context, e);
      // The fee or route changed on the server: get a fresh quote (new
      // key), so the next tap places the order with the new fee.
      if (e.code == 'quote_expired' || e.code == 'quote_mismatch') {
        await _requote();
      }
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    }
  }

  static String _full(TextEditingController street, String? area) =>
      [street.text.trim(), ?area].where((s) => s.isNotEmpty).join(', ');

  Widget _addressField(
    String label,
    TextEditingController text,
    String? area,
    PinAddress? found,
    Key key,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      FieldLabel(
        label,
        child: TextFormField(
          key: key,
          controller: text,
          autovalidateMode: AutovalidateMode.onUserInteractionIfError,
          validator: _required,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: area == null
                ? 'Street, barangay'
                : 'House no., street, building',
            helperText: area == null ? null : '$area (from the pin)',
          ),
        ),
      ),
      if (found != null && found.streetDiffers(text.text))
        StreetHint(
          address: found,
          onUse: () => setState(() => text.text = found.streetLine!),
        ),
    ],
  );

  String? _required(String? v) =>
      (v ?? '').trim().length < 3 ? 'Please fill this in.' : null;

  @override
  Widget build(BuildContext context) {
    final quote = _quote;
    final pins = <MapPin>[
      if (_pickup != null)
        (
          at: _pickup!,
          color: BColors.orangeDeep,
          icon: Icons.inventory_2_rounded,
        ),
      if (_dropoff != null)
        (at: _dropoff!, color: BColors.green, icon: Icons.location_on_rounded),
    ];
    final canPop = context.canPop();
    return Scaffold(
      backgroundColor: BColors.s50,
      body: Form(
        key: _form,
        child: Column(
          children: [
            Container(
              width: double.infinity,
              color: BColors.green,
              padding: EdgeInsets.fromLTRB(
                16,
                MediaQuery.paddingOf(context).top + 20,
                16,
                16,
              ),
              child: Row(
                children: [
                  if (canPop) ...[
                    const BackSquare(dark: true),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Express Delivery',
                          style: bText(
                            20,
                            weight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          'Send a parcel in Oriental Mindoro',
                          style: bText(12, color: const Color(0xB3FFFFFF)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_pickup case final p?)
                    ServiceStatusNote(
                      service: ServiceKind.express,
                      lat: p.latitude,
                      lng: p.longitude,
                    ),
                  BCard(
                    child: Column(
                      children: [
                        _Point(
                          key: const Key('express-pickup'),
                          icon: FontAwesomeIcons.boxOpen,
                          color: BColors.orangeText,
                          tag: 'PICK-UP',
                          set: _pickup != null,
                          text: _full(_pickupText, _pickupArea),
                          onTap: () => _pick(pickup: true),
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
                        _Point(
                          key: const Key('express-dropoff'),
                          icon: FontAwesomeIcons.locationDot,
                          color: BColors.green,
                          tag: 'DROP-OFF',
                          set: _dropoff != null,
                          text: _full(_dropoffText, _dropoffArea),
                          onTap: () => _pick(pickup: false),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (pins.isNotEmpty)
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
                              key: ValueKey(
                                '${_pickup}_${_dropoff}_${quote?.id}',
                              ),
                              center: _pickup ?? _dropoff ?? kCalapanCenter,
                              zoom: 13,
                              children: [
                                if (quote != null)
                                  routeLayer(decodePolyline(quote.polyline6)),
                                pinsLayer(pins),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                            child: Row(
                              children: [
                                const FaIcon(
                                  FontAwesomeIcons.route,
                                  size: 10,
                                  color: BColors.s400,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    quote == null
                                        ? 'Set both points to see the road '
                                              'route.'
                                        : 'Road route '
                                              '${quote.km.toStringAsFixed(2)} '
                                              'km. Fee uses the shortest '
                                              'road route.',
                                    style: bText(11, color: BColors.s400),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  _addressField(
                    'Pick-up address',
                    _pickupText,
                    _pickupArea,
                    _pickupFound,
                    const Key('express-pickup-text'),
                  ),
                  const SizedBox(height: 12),
                  _addressField(
                    'Drop-off address',
                    _dropoffText,
                    _dropoffArea,
                    _dropoffFound,
                    const Key('express-dropoff-text'),
                  ),
                  const SizedBox(height: 12),
                  FieldLabel(
                    'Landmark (optional)',
                    child: TextFormField(
                      controller: _landmark,
                      decoration: const InputDecoration(
                        hintText: 'e.g. near the church',
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Eyebrow('Parcel size'),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (final (i, (size, title, sub, icon)) in const [
                        (
                          ParcelSize.small,
                          'Small',
                          'Fits in a bag',
                          FontAwesomeIcons.envelope,
                        ),
                        (
                          ParcelSize.medium,
                          'Medium',
                          'Shoebox size',
                          FontAwesomeIcons.box,
                        ),
                        (
                          ParcelSize.large,
                          'Large',
                          'Up to 20 kg',
                          FontAwesomeIcons.boxesStacked,
                        ),
                      ].indexed) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(
                          child: _SizeCard(
                            title: title,
                            subtitle: sub,
                            icon: icon,
                            selected: _size == size,
                            onTap: () {
                              if (_size == size) return;
                              setState(() => _size = size);
                              unawaited(_requote());
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 16),
                  FieldLabel(
                    'What is in the parcel?',
                    child: TextFormField(
                      controller: _what,
                      maxLength: 200,
                      decoration: const InputDecoration(
                        hintText: 'e.g. documents, clothes, a cake',
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  FieldLabel(
                    'Sender name (optional)',
                    child: TextFormField(
                      key: const Key('express-sender-name'),
                      controller: _senderName,
                      inputFormatters: [LengthLimitingTextInputFormatter(80)],
                      decoration: const InputDecoration(
                        hintText: 'Who gives the parcel to the rider',
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FieldLabel(
                    'Sender phone (optional)',
                    child: TextFormField(
                      key: const Key('express-sender-phone'),
                      controller: _senderPhone,
                      keyboardType: TextInputType.phone,
                      validator: (v) =>
                          (v ?? '').trim().isEmpty ||
                              PhoneNumber.tryParse(v!) != null
                          ? null
                          : 'Use a PH mobile number, like 0917 123 4567.',
                      decoration: const InputDecoration(
                        hintText: '09XX XXX XXXX',
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FieldLabel(
                    'Recipient name',
                    child: TextFormField(
                      key: const Key('express-recipient-name'),
                      controller: _name,
                      validator: _required,
                      decoration: const InputDecoration(hintText: 'Full name'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FieldLabel(
                    'Recipient phone',
                    child: TextFormField(
                      key: const Key('express-recipient-phone'),
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      validator: (v) => PhoneNumber.tryParse(v ?? '') == null
                          ? 'Use a PH mobile number, like 0917 123 4567.'
                          : null,
                      decoration: const InputDecoration(
                        hintText: '09XX XXX XXXX',
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Eyebrow('Who pays the cash?'),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _PayerBox(
                          label: 'Sender',
                          selected: _payer == ExpressPayer.sender,
                          onTap: () =>
                              setState(() => _payer = ExpressPayer.sender),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _PayerBox(
                          label: 'Recipient',
                          selected: _payer == ExpressPayer.recipient,
                          onTap: () =>
                              setState(() => _payer = ExpressPayer.recipient),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FieldLabel(
                    'Note to the rider (optional)',
                    child: TextFormField(
                      controller: _note,
                      maxLength: 300,
                    ),
                  ),
                  const SizedBox(height: 4),
                  BCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Fare Summary',
                          style: bText(14, weight: FontWeight.w800),
                        ),
                        const SizedBox(height: 8),
                        if (_quoting)
                          const KeyValueRow('Delivery fee', 'Checking…')
                        else if (_quoteError != null)
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  failureText(
                                    _quoteError!,
                                    'Could not get the fee.',
                                  ),
                                  style: bText(12, color: BColors.danger),
                                ),
                              ),
                              TextButton(
                                onPressed: () => unawaited(_requote()),
                                child: const Text('Try again'),
                              ),
                            ],
                          )
                        else if (quote != null) ...[
                          KeyValueRow(
                            'Delivery fee (${quote.km.toStringAsFixed(1)} km '
                            'road, ${sizeLabel(_size)})',
                            quote.fee.format(),
                          ),
                          KeyValueRow('Booking fee', quote.bookingFee.format()),
                          KeyValueRow(
                            'Convenience fee',
                            quote.convenienceFee.format(),
                          ),
                        ] else
                          Text(
                            'Set both points to see the fee.',
                            style: bText(12, color: BColors.s500),
                          ),
                        KeyValueRow(
                          'Payment',
                          'Cash · '
                              '${_payer == ExpressPayer.sender ? 'sender' : 'recipient'}',
                        ),
                        if (quote != null) ...[
                          const Divider(height: 16, color: BColors.s100),
                          KeyValueRow(
                            'Total',
                            quote.total.format(),
                            bold: true,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  CodGate(
                    child: ActionButton(
                      key: const Key('book-express'),
                      label: quote == null
                          ? 'Book Express'
                          : 'Book Express · ${quote.total.format()}',
                      onPressed: quote == null || _quoting ? null : _book,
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

class _Point extends StatelessWidget {
  const _Point({
    required this.icon,
    required this.color,
    required this.tag,
    required this.set,
    required this.text,
    required this.onTap,
    super.key,
  });

  final FaIconData icon;
  final Color color;
  final String tag;
  final bool set;
  final String text;
  final Future<void> Function() onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(12),
    onTap: () => unawaited(onTap()),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          IconTile(icon, size: 32, iconSize: 13, radius: 16, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tag,
                  style: bText(
                    10,
                    weight: FontWeight.w800,
                    color: BColors.s400,
                    letterSpacing: 0.6,
                  ),
                ),
                Text(
                  set ? 'Pinned on the map' : 'Choose a spot',
                  style: bText(14, weight: FontWeight.w800),
                ),
                if (text.isNotEmpty)
                  Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: bText(11, color: BColors.s500),
                  ),
              ],
            ),
          ),
          Text(
            set ? 'Change' : 'Set',
            style: bText(12, weight: FontWeight.w800, color: BColors.green),
          ),
        ],
      ),
    ),
  );
}

class _SizeCard extends StatelessWidget {
  const _SizeCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final FaIconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: Material(
      color: selected ? BColors.mint : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? BColors.green : BColors.s200,
          width: 1.5,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Column(
            children: [
              FaIcon(
                icon,
                size: 18,
                color: selected ? BColors.green : BColors.s400,
              ),
              const SizedBox(height: 6),
              Text(title, style: bText(13, weight: FontWeight.w800)),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: bText(10, color: BColors.s500),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _PayerBox extends StatelessWidget {
  const _PayerBox({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: Material(
      color: selected ? BColors.mint : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? BColors.green : BColors.s200,
          width: 1.5,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: SizedBox(
          height: 46,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FaIcon(
                FontAwesomeIcons.moneyBillWave,
                size: 13,
                color: selected ? BColors.green : BColors.s400,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: bText(
                  13,
                  weight: FontWeight.w700,
                  color: selected ? BColors.green : BColors.s600,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
