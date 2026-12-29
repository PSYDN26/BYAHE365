import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_maps/byahe_maps.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/src/data/profile_providers.dart';
import 'package:feature_profile/src/domain/models.dart';
import 'package:feature_profile/src/presentation/pinned_address.dart';
import 'package:feature_profile/src/presentation/profile_routes.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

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
  late final PinnedAddressController _place;
  late AddressLabel _label;
  late bool _isDefault;

  @override
  void initState() {
    super.initState();
    final a = widget.existing;
    _place = PinnedAddressController(
      street: a?.street ?? '',
      landmark: a?.landmark,
      barangayCode: a?.barangayCode,
      pin: a != null && a.hasPin ? LatLng(a.lat!, a.lng!) : null,
    );
    _label = a?.label ?? AddressLabel.home;
    _isDefault = a?.isDefault ?? false;
  }

  @override
  void dispose() {
    _place.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final problem = await _place.problemBeforeSave();
    if (!mounted) return;
    if (problem != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(problem)));
      return;
    }
    final draft = AddressDraft(
      label: _label,
      barangayCode: _place.barangayCode!,
      street: _place.street.text,
      landmark: _place.landmark.text,
      isDefault: _isDefault,
      lat: _place.pin!.latitude,
      lng: _place.pin!.longitude,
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
                child: PinnedAddressFields(
                  controller: _place,
                  showLandmark: true,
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
