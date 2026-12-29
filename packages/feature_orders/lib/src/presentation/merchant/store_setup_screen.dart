import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_maps/byahe_maps.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/domain/repositories.dart';
import 'package:feature_orders/src/presentation/deposit_qr.dart';
import 'package:feature_orders/src/presentation/merchant/store_move.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Create the store (first time) or edit its details, hours and deposit rule.
class StoreSetupScreen extends StatelessWidget {
  const StoreSetupScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('My store')),
    body: const MyStoreView(),
  );
}

/// Store setup or settings (no app bar), for the web shell.
class MyStoreView extends ConsumerWidget {
  const MyStoreView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(myStoreProvider);
    return store.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: failureText(e, 'Could not load your store.'),
        onRetry: () async => ref.invalidate(myStoreProvider),
      ),
      data: (s) => s == null ? const _CreateStore() : StoreSettings(store: s),
    );
  }
}

class _CreateStore extends ConsumerStatefulWidget {
  const _CreateStore();

  @override
  ConsumerState<_CreateStore> createState() => _CreateStoreState();
}

class _CreateStoreState extends ConsumerState<_CreateStore> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _street = TextEditingController();
  final _phone = TextEditingController();
  StoreKind _kind = StoreKind.restaurant;
  String? _city;
  String? _barangay;
  LatLng? _pin;

  @override
  void dispose() {
    _name.dispose();
    _street.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (!_form.currentState!.validate()) return;
    if (_pin == null) {
      showFailure(context, const RejectedFailure('Please pin your store.'));
      return;
    }
    try {
      await ref
          .read(storeRepositoryProvider)
          .createMyStore(
            name: _name.text.trim(),
            kind: _kind,
            barangayCode: _barangay!,
            street: _street.text.trim(),
            lat: _pin!.latitude,
            lng: _pin!.longitude,
            phone: PhoneNumber.tryParse(_phone.text)?.e164,
          );
      ref.invalidate(myStoreProvider);
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cities = ref.watch(serviceCitiesProvider);
    final city = _city;
    final brgys = city == null ? null : ref.watch(barangaysProvider(city));
    return Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(BSpace.lg),
        children: [
          const Text(
            'Tell us about your store. Our team checks it before it goes live.',
          ),
          const SizedBox(height: BSpace.md),
          SegmentedButton<StoreKind>(
            segments: const [
              ButtonSegment(
                value: StoreKind.restaurant,
                label: Text('Food'),
                icon: Icon(Icons.restaurant_rounded),
              ),
              ButtonSegment(
                value: StoreKind.pasalubong,
                label: Text('Pasalubong'),
                icon: Icon(Icons.card_giftcard_rounded),
              ),
            ],
            selected: {_kind},
            onSelectionChanged: (s) => setState(() => _kind = s.first),
          ),
          TextFormField(
            controller: _name,
            maxLength: 80,
            validator: (v) =>
                (v ?? '').trim().length < 2 ? 'Please add the name.' : null,
            decoration: const InputDecoration(labelText: 'Store name'),
          ),
          DropdownButtonFormField<String>(
            initialValue: _city,
            decoration: const InputDecoration(labelText: 'City / town'),
            validator: (v) => v == null ? 'Please choose.' : null,
            items: [
              for (final c in cities.value ?? const <Place>[])
                DropdownMenuItem(value: c.code, child: Text(c.name)),
            ],
            onChanged: (v) => setState(() {
              _city = v;
              _barangay = null;
            }),
          ),
          DropdownButtonFormField<String>(
            key: ValueKey(_city),
            initialValue: _barangay,
            decoration: const InputDecoration(labelText: 'Barangay'),
            validator: (v) => v == null ? 'Please choose.' : null,
            items: [
              for (final b in brgys?.value ?? const <Place>[])
                DropdownMenuItem(value: b.code, child: Text(b.name)),
            ],
            onChanged: (v) => setState(() => _barangay = v),
          ),
          TextFormField(
            controller: _street,
            validator: (v) =>
                (v ?? '').trim().length < 3 ? 'Please add the street.' : null,
            decoration: const InputDecoration(labelText: 'Street, building'),
          ),
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            validator: (v) =>
                (v ?? '').isEmpty || PhoneNumber.tryParse(v!) != null
                ? null
                : 'Use a PH mobile number.',
            decoration: const InputDecoration(
              labelText: 'Store mobile number (optional)',
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              _pin == null
                  ? Icons.add_location_alt_rounded
                  : Icons.check_circle_rounded,
              color: _pin == null ? BColors.orange : BColors.ok,
            ),
            title: Text(_pin == null ? 'Pin your store on the map' : 'Pinned'),
            onTap: () async {
              final area = await ref.read(serviceAreaProvider.future);
              if (!context.mounted) return;
              final at = await PinPickerScreen.open(
                context,
                initial: _pin,
                title: 'Pin your store',
                serviceArea: area,
                placeSearch: ref.read(placeSearchProvider),
                onSuggestPlace: openSuggestPlace,
                onReportPlace: openReportPlace,
              );
              if (at != null && mounted) setState(() => _pin = at);
            },
          ),
          const SizedBox(height: BSpace.lg),
          ActionButton(label: 'Send for review', onPressed: _create),
        ],
      ),
    );
  }
}

/// Store details, open hours per day and the large-order deposit rule (D27).
class StoreSettings extends ConsumerStatefulWidget {
  const StoreSettings({required this.store, super.key});

  final Store store;

  @override
  ConsumerState<StoreSettings> createState() => _StoreSettingsState();
}

String _km(int meters) {
  final km = meters / 1000;
  return km == km.roundToDouble() ? '${km.round()}' : km.toStringAsFixed(1);
}

const _days = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

class _StoreSettingsState extends ConsumerState<StoreSettings> {
  late final _desc = TextEditingController(text: widget.store.description);
  late final _prep = TextEditingController(
    text: '${widget.store.prepMinutes}',
  );
  late final _limitKm = TextEditingController(
    text: _km(widget.store.deliveryLimitM),
  );
  late final _threshold = TextEditingController(
    text: widget.store.depositThreshold == null
        ? ''
        : '${widget.store.depositThreshold!.centavos ~/ 100}',
  );
  late final _depositValue = TextEditingController(
    text: widget.store.depositPercent != null
        ? '${widget.store.depositPercent}'
        : widget.store.depositFixed != null
        ? '${widget.store.depositFixed!.centavos ~/ 100}'
        : '',
  );
  late bool _accepting = widget.store.acceptingOrders;
  late bool _deposit = widget.store.depositThreshold != null;
  late bool _percent = widget.store.depositFixed == null;
  List<StoreHours>? _hours;

  @override
  void dispose() {
    _desc.dispose();
    _prep.dispose();
    _limitKm.dispose();
    _threshold.dispose();
    _depositValue.dispose();
    super.dispose();
  }

  Future<void> _uploadImage({required bool logo}) async {
    final p = await pickWebp(logo ? PhotoUse.logo : PhotoUse.banner);
    if (p == null) return;
    final repo = ref.read(storeRepositoryProvider);
    try {
      final path = await repo.uploadPhoto(
        widget.store.id,
        p.bytes,
        contentType: p.mimeType,
      );
      await repo.updateMyStore(widget.store.id, {
        logo ? 'logo_path' : 'cover_path': path,
      });
      ref.invalidate(myStoreProvider);
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    }
  }

  Future<void> _save() async {
    final prep = int.tryParse(_prep.text);
    final limitKm = double.tryParse(_limitKm.text.trim());
    final threshold = int.tryParse(_threshold.text);
    final value = int.tryParse(_depositValue.text);
    if (prep == null || prep < 5 || prep > 120) {
      showFailure(
        context,
        const RejectedFailure('Preparing time must be 5 to 120 minutes.'),
      );
      return;
    }
    if (limitKm == null || limitKm < 1 || limitKm > 20) {
      showFailure(
        context,
        const RejectedFailure('Delivery limit must be 1 to 20 km.'),
      );
      return;
    }
    if (_deposit &&
        (threshold == null ||
            threshold < 1 ||
            value == null ||
            value < 1 ||
            (_percent && value > 100))) {
      showFailure(
        context,
        const RejectedFailure('Please check the deposit rule.'),
      );
      return;
    }
    final repo = ref.read(storeRepositoryProvider);
    try {
      await repo.updateMyStore(widget.store.id, {
        'description': _desc.text.trim().isEmpty ? null : _desc.text.trim(),
        'accepting_orders': _accepting,
        'prep_minutes': prep,
        'delivery_limit_m': (limitKm * 1000).round(),
        'deposit_threshold_centavos': _deposit ? threshold! * 100 : null,
        'deposit_kind': _deposit ? (_percent ? 'percent' : 'fixed') : null,
        'deposit_value': _deposit ? (_percent ? value : value! * 100) : null,
      });
      final hours = _hours;
      if (hours != null) await repo.saveHours(widget.store.id, hours);
      ref
        ..invalidate(myStoreProvider)
        ..invalidate(storeHoursProvider(widget.store.id));
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Saved.')));
      }
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    }
  }

  Future<void> _editDay(int day, List<StoreHours> current) async {
    final existing = current.where((h) => h.weekday == day).firstOrNull;
    TimeOfDay parse(String hhmm) => TimeOfDay(
      hour: int.parse(hhmm.substring(0, 2)),
      minute: int.parse(hhmm.substring(3, 5)),
    );
    String fmt(TimeOfDay t) =>
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    final opens = await showTimePicker(
      context: context,
      helpText: '${_days[day]}: opens at',
      initialTime: parse(existing?.opens ?? '08:00'),
    );
    if (opens == null || !mounted) return;
    final closes = await showTimePicker(
      context: context,
      helpText: '${_days[day]}: closes at',
      initialTime: parse(existing?.closes ?? '20:00'),
    );
    if (closes == null || !mounted) return;
    if (fmt(closes).compareTo(fmt(opens)) <= 0) {
      showFailure(
        context,
        const RejectedFailure('Closing time must be after opening time.'),
      );
      return;
    }
    setState(() {
      _hours = [
        ...current.where((h) => h.weekday != day),
        StoreHours(weekday: day, opens: fmt(opens), closes: fmt(closes)),
      ]..sort((a, b) => a.weekday.compareTo(b.weekday));
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    final loaded = ref.watch(storeHoursProvider(s.id));
    final hours = _hours ?? loaded.value ?? const <StoreHours>[];
    return ListView(
      padding: const EdgeInsets.all(BSpace.lg),
      children: [
        if (s.status != StoreStatus.live)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF7ED),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFFED7AA)),
            ),
            child: Row(
              children: [
                const FaIcon(
                  FA.circleInfo,
                  size: 14,
                  color: BColors.orangeText,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.status == StoreStatus.paused
                        ? 'Your store is paused by our team.'
                        : 'Your store is waiting for approval. You can set it up now.',
                    style: bText(
                      12,
                      weight: FontWeight.w600,
                      color: const Color(0xFF9A3412),
                    ),
                  ),
                ),
              ],
            ),
          ),
        SectionCard(
          title: 'Store',
          icon: FA.store,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Photo(s.logoUrl, size: 64, icon: Icons.storefront_rounded),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.name, style: bText(17, weight: FontWeight.w800)),
                        Text(s.street, style: bText(12, color: BColors.s500)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    key: const Key('store-logo'),
                    onPressed: () => unawaited(_uploadImage(logo: true)),
                    icon: const FaIcon(FA.image, size: 13),
                    label: const Text('Change logo'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('store-cover'),
                    onPressed: () => unawaited(_uploadImage(logo: false)),
                    icon: const FaIcon(FA.panorama, size: 13),
                    label: const Text('Change cover photo'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              SwitchListTile(
                key: const Key('store-accepting'),
                contentPadding: EdgeInsets.zero,
                value: _accepting,
                title: Text(
                  'Taking orders now',
                  style: bText(14, weight: FontWeight.w700),
                ),
                subtitle: Text(
                  _accepting
                      ? 'Customers can order during open hours.'
                      : 'Customers see the store as closed.',
                  style: bText(12, color: BColors.s500),
                ),
                onChanged: (v) => setState(() => _accepting = v),
              ),
            ],
          ),
        ),
        SectionCard(
          title: 'Address',
          icon: FA.locationDot,
          child: StoreAddressSection(store: s),
        ),
        SectionCard(
          title: 'About',
          icon: FA.penToSquare,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FieldLabel(
                'About the store',
                child: TextField(
                  controller: _desc,
                  maxLength: 500,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    hintText: 'Home-cooked Filipino meals since 1998',
                  ),
                ),
              ),
              FieldLabel(
                'Usual preparing time (minutes)',
                child: TextField(
                  controller: _prep,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(hintText: '20'),
                ),
              ),
              FieldLabel(
                'Delivery limit by road (km)',
                child: TextField(
                  key: const Key('store-delivery-limit'),
                  controller: _limitKm,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    hintText: '7',
                    helperText:
                        'Customers farther than this by road cannot order.',
                  ),
                ),
              ),
            ],
          ),
        ),
        SectionCard(
          title: 'Open hours',
          icon: FA.solidClock,
          child: Column(
            children: [
              for (var d = 0; d < 7; d++)
                _DayRow(
                  day: _days[d],
                  hours: hours
                      .where((h) => h.weekday == d)
                      .map((h) => '${h.opens} – ${h.closes}')
                      .firstOrNull,
                  onEdit: () => unawaited(_editDay(d, hours)),
                  onClose: () => setState(
                    () => _hours = hours.where((h) => h.weekday != d).toList(),
                  ),
                ),
            ],
          ),
        ),
        SectionCard(
          title: 'Large-order deposit',
          icon: FA.moneyBillWave,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                key: const Key('store-deposit'),
                contentPadding: EdgeInsets.zero,
                value: _deposit,
                title: Text(
                  'Ask a deposit for large orders',
                  style: bText(14, weight: FontWeight.w700),
                ),
                subtitle: Text(
                  'The customer pays you the deposit first. It is taken off '
                  'the cash the rider collects.',
                  style: bText(12, color: BColors.s500),
                ),
                onChanged: (v) => setState(() => _deposit = v),
              ),
              if (_deposit) ...[
                FieldLabel(
                  'Large order: items total of at least',
                  child: TextField(
                    controller: _threshold,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(prefixText: '₱ '),
                  ),
                ),
                const SizedBox(height: 12),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('Percent')),
                    ButtonSegment(value: false, label: Text('Fixed ₱')),
                  ],
                  selected: {_percent},
                  onSelectionChanged: (v) => setState(() => _percent = v.first),
                ),
                FieldLabel(
                  _percent ? 'Deposit (%)' : 'Deposit amount',
                  child: TextField(
                    controller: _depositValue,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      prefixText: _percent ? null : '₱ ',
                      suffixText: _percent ? '%' : null,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                DepositQrSection(storeId: widget.store.id),
              ],
            ],
          ),
        ),
        const SizedBox(height: BSpace.md),
        ActionButton(
          key: const Key('store-save'),
          label: 'Save changes',
          onPressed: _save,
        ),
      ],
    );
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow({
    required this.day,
    required this.hours,
    required this.onEdit,
    required this.onClose,
  });

  final String day;
  final String? hours;
  final VoidCallback onEdit;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        SizedBox(
          width: 96,
          child: Text(day, style: bText(13, weight: FontWeight.w700)),
        ),
        Expanded(
          child: Text(
            hours ?? 'Closed',
            style: bText(
              13,
              weight: FontWeight.w600,
              color: hours == null ? BColors.s400 : BColors.greenDark,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Set hours',
          onPressed: onEdit,
          icon: const FaIcon(FA.penToSquare, size: 14, color: BColors.s500),
        ),
        IconButton(
          tooltip: 'Closed this day',
          onPressed: hours == null ? null : onClose,
          icon: const FaIcon(FA.ban, size: 14, color: BColors.s500),
        ),
      ],
    ),
  );
}
