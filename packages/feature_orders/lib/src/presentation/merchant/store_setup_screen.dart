import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_maps/byahe_maps.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/domain/repositories.dart';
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
              final at = await PinPickerScreen.open(context, initial: _pin);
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

const _days = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

class _StoreSettingsState extends ConsumerState<StoreSettings> {
  late final _desc = TextEditingController(text: widget.store.description);
  late final _prep = TextEditingController(
    text: '${widget.store.prepMinutes}',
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
    final threshold = int.tryParse(_threshold.text);
    final value = int.tryParse(_depositValue.text);
    if (prep == null || prep < 5 || prep > 120) {
      showFailure(
        context,
        const RejectedFailure('Preparing time must be 5 to 120 minutes.'),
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
          Card(
            color: BColors.cream,
            child: Padding(
              padding: const EdgeInsets.all(BSpace.md),
              child: Text(
                s.status == StoreStatus.paused
                    ? 'Your store is paused by our team.'
                    : 'Your store is under review. You can set it up now.',
              ),
            ),
          ),
        Text(
          s.name,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
        ),
        Text(s.street, style: const TextStyle(color: BColors.muted)),
        const SizedBox(height: BSpace.md),
        Row(
          children: [
            Photo(s.logoUrl, size: 64, icon: Icons.storefront_rounded),
            const SizedBox(width: BSpace.md),
            OutlinedButton(
              onPressed: () => unawaited(_uploadImage(logo: true)),
              child: const Text('Logo'),
            ),
            const SizedBox(width: BSpace.sm),
            OutlinedButton(
              onPressed: () => unawaited(_uploadImage(logo: false)),
              child: const Text('Cover photo'),
            ),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _accepting,
          title: const Text('Taking orders now'),
          onChanged: (v) => setState(() => _accepting = v),
        ),
        TextField(
          controller: _desc,
          maxLength: 500,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'About the store'),
        ),
        TextField(
          controller: _prep,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(
            labelText: 'Usual preparing time (minutes)',
          ),
        ),
        const Divider(height: BSpace.xl),
        const Text(
          'Open hours',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        for (var d = 0; d < 7; d++)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(_days[d]),
            subtitle: Text(
              hours
                      .where((h) => h.weekday == d)
                      .map((h) => '${h.opens} to ${h.closes}')
                      .firstOrNull ??
                  'Closed',
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Set hours',
                  onPressed: () => unawaited(_editDay(d, hours)),
                  icon: const Icon(Icons.edit_rounded),
                ),
                IconButton(
                  tooltip: 'Closed this day',
                  onPressed: () => setState(
                    () => _hours = hours.where((h) => h.weekday != d).toList(),
                  ),
                  icon: const Icon(Icons.block_rounded),
                ),
              ],
            ),
          ),
        const Divider(height: BSpace.xl),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _deposit,
          title: const Text('Ask a deposit for large orders'),
          subtitle: const Text(
            'The customer pays you the deposit first. It is taken off the '
            'cash the rider collects.',
          ),
          onChanged: (v) => setState(() => _deposit = v),
        ),
        if (_deposit) ...[
          TextField(
            controller: _threshold,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'Large order: items total of at least',
              prefixText: '₱ ',
            ),
          ),
          const SizedBox(height: BSpace.sm),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('Percent')),
              ButtonSegment(value: false, label: Text('Fixed ₱')),
            ],
            selected: {_percent},
            onSelectionChanged: (v) => setState(() => _percent = v.first),
          ),
          TextField(
            controller: _depositValue,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: _percent ? 'Deposit (%)' : 'Deposit amount',
              prefixText: _percent ? null : '₱ ',
              suffixText: _percent ? '%' : null,
            ),
          ),
        ],
        const SizedBox(height: BSpace.xl),
        ActionButton(label: 'Save', onPressed: _save),
      ],
    );
  }
}
