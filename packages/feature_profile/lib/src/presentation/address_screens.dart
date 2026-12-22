import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_maps/byahe_maps.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/src/data/place_search.dart';
import 'package:feature_profile/src/data/profile_providers.dart';
import 'package:feature_profile/src/domain/models.dart';
import 'package:feature_profile/src/presentation/profile_routes.dart';
import 'package:feature_profile/src/presentation/suggest_place.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// City code of a 10-digit PSGC barangay code (e.g. 1705205001 -> 1705205000).
String cityCodeOf(String barangayCode) => '${barangayCode.substring(0, 7)}000';

class AddressListScreen extends ConsumerWidget {
  const AddressListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(myAddressesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Saved addresses')),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: BColors.s100)),
          ),
          child: ActionButton(
            label: 'Add address',
            variant: ActionButtonVariant.accent,
            icon: Icons.add_rounded,
            onPressed: () async {
              await context.push(ProfilePaths.newAddress);
            },
          ),
        ),
      ),
      body: list.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          message: e is AppFailure ? e.message : 'Could not load addresses.',
          onRetry: () async => ref.invalidate(myAddressesProvider),
        ),
        data: (items) => items.isEmpty
            ? const EmptyView(
                icon: Icons.location_on_rounded,
                title: 'No saved addresses',
                message: 'Add your home or work address for faster checkout.',
              )
            : RefreshIndicator(
                onRefresh: () async => ref.invalidate(myAddressesProvider),
                child: ListView.separated(
                  padding: const EdgeInsets.all(BSpace.lg),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: BSpace.sm),
                  itemBuilder: (context, i) {
                    final a = items[i];
                    return BCard(
                      padding: const EdgeInsets.all(14),
                      onTap: () => unawaited(
                        context.push(ProfilePaths.editAddress, extra: a),
                      ),
                      child: Row(
                        children: [
                          IconTile(
                            switch (a.label) {
                              AddressLabel.home => FA.house,
                              AddressLabel.work => FA.briefcase,
                              AddressLabel.other => FA.locationDot,
                            },
                            size: 40,
                            iconSize: 16,
                          ),
                          const SizedBox(width: BSpace.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      a.label.text,
                                      style: bText(14, weight: FontWeight.w800),
                                    ),
                                    if (a.isDefault) ...[
                                      const SizedBox(width: 6),
                                      const Tag('DEFAULT', size: 9),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  a.oneLine,
                                  style: bText(
                                    12,
                                    color: BColors.s600,
                                    height: 1.4,
                                  ),
                                ),
                                if (a.landmark != null &&
                                    a.landmark!.trim().isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    a.landmark!,
                                    style: bText(11, color: BColors.s400),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: BSpace.sm),
                          const FaIcon(
                            FA.chevronRight,
                            size: 12,
                            color: BColors.s400,
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
      ),
    );
  }
}

class AddressFormScreen extends ConsumerStatefulWidget {
  const AddressFormScreen({this.existing, super.key});

  final SavedAddress? existing;

  @override
  ConsumerState<AddressFormScreen> createState() => _AddressFormScreenState();
}

class _AddressFormScreenState extends ConsumerState<AddressFormScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _street;
  late final TextEditingController _landmark;
  late AddressLabel _label;
  late bool _isDefault;
  String? _cityCode;
  String? _barangayCode;
  LatLng? _pin;

  @override
  void initState() {
    super.initState();
    final a = widget.existing;
    _street = TextEditingController(text: a?.street ?? '');
    _landmark = TextEditingController(text: a?.landmark ?? '');
    _label = a?.label ?? AddressLabel.home;
    _isDefault = a?.isDefault ?? false;
    _barangayCode = a?.barangayCode;
    _cityCode = a == null ? null : cityCodeOf(a.barangayCode);
    _pin = a != null && a.hasPin ? LatLng(a.lat!, a.lng!) : null;
  }

  @override
  void dispose() {
    _street.dispose();
    _landmark.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_pin == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please pin the spot on the map.')),
      );
      return;
    }
    final draft = AddressDraft(
      label: _label,
      barangayCode: _barangayCode!,
      street: _street.text,
      landmark: _landmark.text,
      isDefault: _isDefault,
      lat: _pin!.latitude,
      lng: _pin!.longitude,
    );
    final repo = ref.read(addressRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final existing = widget.existing;
      if (existing == null) {
        await repo.add(draft);
      } else {
        await repo.update(existing.id, draft);
      }
      ref.invalidate(myAddressesProvider);
      if (mounted) context.pop();
    } on AppFailure catch (f) {
      messenger.showSnackBar(SnackBar(content: Text(f.message)));
    }
  }

  Future<void> _delete() async {
    final existing = widget.existing;
    if (existing == null) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(addressRepositoryProvider).delete(existing.id);
      ref.invalidate(myAddressesProvider);
      if (mounted) context.pop();
    } on AppFailure catch (f) {
      messenger.showSnackBar(SnackBar(content: Text(f.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cities = ref.watch(serviceCitiesProvider);
    final cityCode = _cityCode;
    final barangays = cityCode == null
        ? null
        : ref.watch(barangaysProvider(cityCode));
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'Add address' : 'Edit address'),
      ),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(BSpace.lg),
            children: [
              BCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Eyebrow('Label'),
                    const SizedBox(height: 10),
                    ChipRow(
                      [for (final l in AddressLabel.values) l.text],
                      AddressLabel.values.indexOf(_label),
                      (i) => setState(() => _label = AddressLabel.values[i]),
                      icons: const [FA.house, FA.briefcase, FA.locationDot],
                      padding: EdgeInsets.zero,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: BSpace.md),
              BCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Eyebrow('Address details'),
                    const SizedBox(height: BSpace.md),
                    DropdownButtonFormField<String>(
                      initialValue: _cityCode,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'City / town',
                      ),
                      items: [
                        for (final c in cities.value ?? const <Place>[])
                          DropdownMenuItem(value: c.code, child: Text(c.name)),
                      ],
                      onChanged: (v) => setState(() {
                        _cityCode = v;
                        _barangayCode = null;
                      }),
                      validator: (v) =>
                          v == null ? 'Choose your city or town.' : null,
                    ),
                    if (cities.hasError)
                      Padding(
                        padding: const EdgeInsets.only(top: BSpace.sm),
                        child: Text(
                          'Could not load places. Check your connection.',
                          style: bText(12, color: BColors.danger),
                        ),
                      ),
                    const SizedBox(height: BSpace.md),
                    DropdownButtonFormField<String>(
                      key: ValueKey(_cityCode),
                      initialValue: _barangayCode,
                      isExpanded: true,
                      menuMaxHeight: 400,
                      decoration: const InputDecoration(labelText: 'Barangay'),
                      items: [
                        for (final b in barangays?.value ?? const <Place>[])
                          DropdownMenuItem(value: b.code, child: Text(b.name)),
                      ],
                      onChanged: (v) => setState(() => _barangayCode = v),
                      validator: (v) =>
                          v == null ? 'Choose your barangay.' : null,
                    ),
                    const SizedBox(height: BSpace.md),
                    TextFormField(
                      controller: _street,
                      textCapitalization: TextCapitalization.words,
                      maxLength: 160,
                      decoration: const InputDecoration(
                        labelText: 'House no., street, building',
                        counterText: '',
                      ),
                      validator: (v) => (v ?? '').trim().length < 3
                          ? 'Enter the house number and street.'
                          : null,
                    ),
                    const SizedBox(height: BSpace.md),
                    TextFormField(
                      controller: _landmark,
                      maxLength: 160,
                      decoration: const InputDecoration(
                        labelText: 'Landmark (optional)',
                        hintText:
                            'Near the blue gate, beside the sari-sari store',
                        counterText: '',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: BSpace.md),
              BCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(child: Eyebrow('Map pin')),
                        Tag(
                          _pin == null ? 'Required' : 'Pinned',
                          background: _pin == null
                              ? BColors.cream
                              : BColors.okBg,
                          foreground: _pin == null
                              ? BColors.orangeText
                              : BColors.okText,
                          size: 10,
                        ),
                      ],
                    ),
                    const SizedBox(height: BSpace.sm),
                    if (_pin != null) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: PinPreview(point: _pin!),
                      ),
                      const SizedBox(height: BSpace.md),
                    ] else ...[
                      Text(
                        'Drop a pin so your rider finds your exact gate.',
                        style: bText(12, color: BColors.s500),
                      ),
                      const SizedBox(height: BSpace.md),
                    ],
                    OutlinedButton.icon(
                      icon: const FaIcon(FA.locationDot, size: 15),
                      label: Text(_pin == null ? 'Pin on map' : 'Move the pin'),
                      onPressed: () async {
                        final p = await PinPickerScreen.open(
                          context,
                          initial: _pin,
                          placeSearch: ref.read(placeSearchProvider),
                          onSuggestPlace: openSuggestPlace,
                          onReportPlace: openReportPlace,
                        );
                        if (p != null) setState(() => _pin = p);
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: BSpace.md),
              BCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 4,
                ),
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Use as my default address'),
                  subtitle: const Text('Selected first when you check out'),
                  value: _isDefault,
                  onChanged: (v) => setState(() => _isDefault = v),
                ),
              ),
              const SizedBox(height: BSpace.lg),
              ActionButton(label: 'Save address', onPressed: _save),
              if (widget.existing != null) ...[
                const SizedBox(height: BSpace.sm),
                ActionButton(
                  label: 'Delete address',
                  variant: ActionButtonVariant.danger,
                  onPressed: _delete,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
