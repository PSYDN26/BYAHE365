import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_maps/byahe_maps.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/presentation/customer/cod_gate.dart';
import 'package:feature_orders/src/presentation/order_routes.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Express parcel booking: pins, size add-on, payer, recipient (cash only).
class ExpressScreen extends ConsumerStatefulWidget {
  const ExpressScreen({super.key});

  @override
  ConsumerState<ExpressScreen> createState() => _ExpressScreenState();
}

class _ExpressScreenState extends ConsumerState<ExpressScreen> {
  final _form = GlobalKey<FormState>();
  final _pickupText = TextEditingController();
  final _dropoffText = TextEditingController();
  final _landmark = TextEditingController();
  final _what = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _note = TextEditingController();
  LatLng? _pickup;
  LatLng? _dropoff;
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
    final at = await PinPickerScreen.open(
      context,
      initial: pickup ? _pickup : _dropoff,
    );
    if (at == null || !mounted) return;
    setState(() => pickup ? _pickup = at : _dropoff = at);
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
              pickupText: _pickupText.text.trim(),
              dropoffText: _dropoffText.text.trim(),
              dropoffLandmark: _landmark.text.trim(),
              parcelDescription: _what.text.trim(),
              payer: _payer,
              recipientName: _name.text.trim(),
              recipientPhone: PhoneNumber.tryParse(_phone.text)!.e164,
              note: _note.text.trim(),
            ),
          );
      if (mounted) context.go(OrderPaths.order(placed.orderId));
    } on RejectedFailure catch (e) {
      if (!mounted) return;
      showFailure(context, e);
      if (e.code == 'quote_expired') await _requote();
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    }
  }

  String? _required(String? v) =>
      (v ?? '').trim().length < 3 ? 'Please fill this in.' : null;

  @override
  Widget build(BuildContext context) {
    final quote = _quote;
    final pins = <MapPin>[
      if (_pickup != null)
        (at: _pickup!, color: BColors.green, icon: Icons.location_on_rounded),
      if (_dropoff != null)
        (at: _dropoff!, color: BColors.orange, icon: Icons.flag_rounded),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Express parcel')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(BSpace.lg),
          children: [
            if (quote != null || pins.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(BRadius.card),
                child: SizedBox(
                  height: 200,
                  child: ByaheMap(
                    key: ValueKey('${_pickup}_${_dropoff}_${quote?.id}'),
                    center: _pickup ?? _dropoff ?? kCalapanCenter,
                    zoom: 13,
                    children: [
                      if (quote != null)
                        routeLayer(decodePolyline(quote.polyline6)),
                      pinsLayer(pins),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: BSpace.md),
            _PinTile(
              label: 'Pick-up spot',
              set: _pickup != null,
              onTap: () => _pick(pickup: true),
            ),
            TextFormField(
              controller: _pickupText,
              validator: _required,
              decoration: const InputDecoration(
                labelText: 'Pick-up address (street, barangay)',
              ),
            ),
            const SizedBox(height: BSpace.md),
            _PinTile(
              label: 'Drop-off spot',
              set: _dropoff != null,
              onTap: () => _pick(pickup: false),
            ),
            TextFormField(
              controller: _dropoffText,
              validator: _required,
              decoration: const InputDecoration(
                labelText: 'Drop-off address (street, barangay)',
              ),
            ),
            TextFormField(
              controller: _landmark,
              decoration: const InputDecoration(
                labelText: 'Landmark (optional)',
              ),
            ),
            const SizedBox(height: BSpace.lg),
            const Text(
              'Parcel size',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: BSpace.sm),
            SegmentedButton<ParcelSize>(
              segments: const [
                ButtonSegment(value: ParcelSize.small, label: Text('Small')),
                ButtonSegment(value: ParcelSize.medium, label: Text('Medium')),
                ButtonSegment(value: ParcelSize.large, label: Text('Large')),
              ],
              selected: {_size},
              onSelectionChanged: (s) {
                setState(() => _size = s.first);
                unawaited(_requote());
              },
            ),
            TextFormField(
              controller: _what,
              maxLength: 200,
              decoration: const InputDecoration(
                labelText: 'What is inside? (for the rider)',
              ),
            ),
            const Text(
              'Recipient',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            TextFormField(
              controller: _name,
              validator: _required,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              validator: (v) => PhoneNumber.tryParse(v ?? '') == null
                  ? 'Use a PH mobile number, like 0917 123 4567.'
                  : null,
              decoration: const InputDecoration(labelText: 'Mobile number'),
            ),
            const SizedBox(height: BSpace.lg),
            const Text(
              'Who pays the rider (cash)?',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            RadioGroup<ExpressPayer>(
              groupValue: _payer,
              onChanged: (v) => setState(() => _payer = v!),
              child: const Column(
                children: [
                  RadioListTile(
                    contentPadding: EdgeInsets.zero,
                    value: ExpressPayer.sender,
                    title: Text('Me, at pick-up'),
                  ),
                  RadioListTile(
                    contentPadding: EdgeInsets.zero,
                    value: ExpressPayer.recipient,
                    title: Text('The recipient, at drop-off'),
                  ),
                ],
              ),
            ),
            TextFormField(
              controller: _note,
              maxLength: 300,
              decoration: const InputDecoration(
                labelText: 'Note to the rider (optional)',
              ),
            ),
            if (_quoting)
              const Text('Checking the fee…')
            else if (_quoteError != null)
              Text(
                failureText(_quoteError!, 'Could not get the fee.'),
                style: const TextStyle(color: BColors.danger),
              )
            else if (quote != null)
              MoneyRow(
                'Fee (${quote.km.toStringAsFixed(1)} km road route, '
                '${sizeLabel(_size)})',
                quote.fee,
                bold: true,
              )
            else
              const Text(
                'Set both spots on the map to see the fee.',
                style: TextStyle(color: BColors.muted),
              ),
            const SizedBox(height: BSpace.lg),
            CodGate(
              child: ActionButton(
                key: const Key('book-express'),
                label: 'Book rider',
                variant: ActionButtonVariant.accent,
                onPressed: quote == null || _quoting ? null : _book,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PinTile extends StatelessWidget {
  const _PinTile({required this.label, required this.set, required this.onTap});

  final String label;
  final bool set;
  final Future<void> Function() onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(
      set ? Icons.check_circle_rounded : Icons.add_location_alt_rounded,
      color: set ? BColors.ok : BColors.orange,
    ),
    title: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
    subtitle: Text(set ? 'Pinned on the map' : 'Tap to pin on the map'),
    onTap: () => unawaited(onTap()),
  );
}
