import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_maps/byahe_maps.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/src/data/profile_providers.dart';
import 'package:feature_profile/src/domain/models.dart';
import 'package:feature_profile/src/presentation/profile_routes.dart';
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
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: BColors.orange,
        foregroundColor: Colors.white,
        onPressed: () => unawaited(context.push(ProfilePaths.newAddress)),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add address'),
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
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: BSpace.sm),
                itemBuilder: (context, i) {
                  final a = items[i];
                  return Card(
                    child: ListTile(
                      leading: Icon(
                        switch (a.label) {
                          AddressLabel.home => Icons.home_rounded,
                          AddressLabel.work => Icons.work_rounded,
                          AddressLabel.other => Icons.place_rounded,
                        },
                        color: BColors.green,
                      ),
                      title: Text(
                        a.isDefault
                            ? '${a.label.text}  •  Default'
                            : a.label.text,
                      ),
                      subtitle: Text(a.oneLine),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => unawaited(
                        context.push(ProfilePaths.editAddress, extra: a),
                      ),
                    ),
                  );
                },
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
              Wrap(
                spacing: BSpace.sm,
                children: [
                  for (final l in AddressLabel.values)
                    ChoiceChip(
                      label: Text(l.text),
                      selected: _label == l,
                      onSelected: (_) => setState(() => _label = l),
                    ),
                ],
              ),
              const SizedBox(height: BSpace.lg),
              DropdownButtonFormField<String>(
                initialValue: _cityCode,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'City / town'),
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
                const Padding(
                  padding: EdgeInsets.only(top: BSpace.sm),
                  child: Text('Could not load places. Check your connection.'),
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
                validator: (v) => v == null ? 'Choose your barangay.' : null,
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
                  hintText: 'Near the blue gate, beside the sari-sari store',
                  counterText: '',
                ),
              ),
              const SizedBox(height: BSpace.md),
              if (_pin != null) ...[
                PinPreview(point: _pin!),
                const SizedBox(height: BSpace.sm),
              ],
              OutlinedButton.icon(
                icon: const Icon(Icons.pin_drop_rounded),
                label: Text(_pin == null ? 'Pin on map' : 'Move the pin'),
                onPressed: () async {
                  final p = await PinPickerScreen.open(context, initial: _pin);
                  if (p != null) setState(() => _pin = p);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Use as my default address'),
                value: _isDefault,
                onChanged: (v) => setState(() => _isDefault = v),
              ),
              const SizedBox(height: BSpace.lg),
              ActionButton(label: 'Save address', onPressed: _save),
              if (widget.existing != null) ...[
                const SizedBox(height: BSpace.sm),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: BColors.danger),
                  onPressed: () => unawaited(_delete()),
                  child: const Text('Delete address'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
