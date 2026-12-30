import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_admin/src/admin_data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

final faresProvider = FutureProvider<List<FareRow>>(
  (ref) => ref.watch(adminRepositoryProvider).fares(),
);

final fixedFeesProvider = FutureProvider<FixedFees>(
  (ref) => ref.watch(adminRepositoryProvider).fixedFees(),
);

const _serviceNames = {
  'food': 'Food',
  'pasalubong': 'Pasalubong',
  'express': 'Express',
};

String _pesos(Money m) => m.centavos % 100 == 0
    ? '${m.centavos ~/ 100}'
    : (m.centavos / 100).toStringAsFixed(2);

int? _toCentavos(String text) {
  final v = double.tryParse(text.trim());
  return v == null || v < 0 ? null : (v * 100).round();
}

String _km(int m) =>
    m % 1000 == 0 ? '${m ~/ 1000} km' : '${(m / 1000).toStringAsFixed(1)} km';

/// Delivery fares (B365-028). Managers see them; executives and up change
/// them. Each change is a new version, so old quotes and orders keep theirs.
class FaresAdmin extends ConsumerWidget {
  const FaresAdmin({required this.canEdit, super.key});

  final bool canEdit;

  Future<void> _edit(BuildContext context, WidgetRef ref, FareRow f) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => FareEditDialog(current: f),
    );
    if (saved ?? false) ref.invalidate(faresProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fares = ref.watch(faresProvider);
    return fares.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: e is AppFailure ? e.message : 'Could not load fares.',
        onRetry: () async => ref.invalidate(faresProvider),
      ),
      data: (rows) {
        if (rows.isEmpty) {
          return const EmptyView(
            icon: Icons.payments_outlined,
            title: 'No fares yet',
          );
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              canEdit
                  ? 'A change applies to new quotes at once. Orders already '
                        'placed keep their fee.'
                  : 'Only executives can change fares.',
              style: context.bText(13, color: context.colors.s500),
            ),
            const SizedBox(height: 12),
            _FixedFeesCard(canEdit: canEdit),
            for (final service in _serviceNames.keys)
              if (rows.where((r) => r.service == service).toList()
                  case final versions when versions.isNotEmpty)
                _ServiceCard(
                  name: _serviceNames[service]!,
                  versions: versions,
                  onEdit: canEdit
                      ? () => unawaited(
                          _edit(
                            context,
                            ref,
                            versions.firstWhere(
                              (v) => v.active,
                              orElse: () => versions.first,
                            ),
                          ),
                        )
                      : null,
                ),
          ],
        );
      },
    );
  }
}

/// Byahe365's share: two fixed fees on every delivery, no percentage.
class _FixedFeesCard extends ConsumerWidget {
  const _FixedFeesCard({required this.canEdit});

  final bool canEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fees = ref.watch(fixedFeesProvider);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: BCard(
        key: const Key('fixed-fees'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Fixed fees on every delivery',
                    style: context.bText(16, weight: FontWeight.w800),
                  ),
                ),
                if (fees.value case final f? when canEdit)
                  TextButton.icon(
                    key: const Key('fixed-fees-edit'),
                    onPressed: () async {
                      final saved = await showDialog<bool>(
                        context: context,
                        builder: (_) => FixedFeesDialog(current: f),
                      );
                      if (saved ?? false) ref.invalidate(fixedFeesProvider);
                    },
                    icon: const Icon(Icons.edit_rounded, size: 18),
                    label: const Text('Change'),
                  ),
              ],
            ),
            fees.when(
              loading: () => const Text('Loading…'),
              error: (_, _) => Row(
                children: [
                  const Expanded(child: Text('Could not load the fees.')),
                  TextButton(
                    onPressed: () => ref.invalidate(fixedFeesProvider),
                    child: const Text('Try again'),
                  ),
                ],
              ),
              data: (f) => Text(
                'Booking fee ${f.booking} and convenience fee '
                '${f.convenience}. The customer pays them on top of the '
                'delivery fee, and the rider hands in '
                '${f.booking + f.convenience} per delivery to Byahe365.',
                style: context.bText(13),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pesos in, centavos out; the server re-checks the limits.
class FixedFeesDialog extends ConsumerStatefulWidget {
  const FixedFeesDialog({required this.current, super.key});

  final FixedFees current;

  @override
  ConsumerState<FixedFeesDialog> createState() => _FixedFeesDialogState();
}

class _FixedFeesDialogState extends ConsumerState<FixedFeesDialog> {
  late final _booking = TextEditingController(
    text: _pesos(widget.current.booking),
  );
  late final _convenience = TextEditingController(
    text: _pesos(widget.current.convenience),
  );
  final _reason = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _booking.dispose();
    _convenience.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final booking = _toCentavos(_booking.text);
    final convenience = _toCentavos(_convenience.text);
    if (booking == null || convenience == null) {
      setState(() => _error = 'Use numbers only in every box.');
      return;
    }
    if (_reason.text.trim().length < 5) {
      setState(() => _error = 'Write why the fees change.');
      return;
    }
    try {
      await ref.read(adminRepositoryProvider).setFixedFees((
        booking: Money(booking),
        convenience: Money(convenience),
      ), reason: _reason.text.trim());
      if (mounted) Navigator.of(context).pop(true);
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Widget _field(String key, String label, TextEditingController c) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: TextField(
      key: Key(key),
      controller: c,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.]'))],
      decoration: InputDecoration(labelText: label, suffixText: '₱'),
    ),
  );

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Change the fixed fees'),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _field('fixed-booking', 'Booking fee', _booking),
            _field('fixed-convenience', 'Convenience fee', _convenience),
            TextField(
              key: const Key('fixed-reason'),
              controller: _reason,
              maxLength: 200,
              decoration: const InputDecoration(
                labelText: 'Why (kept in the audit log)',
              ),
            ),
            if (_error case final e?)
              Text(
                e,
                key: const Key('fixed-error'),
                style: context.bText(13, color: context.colors.orangeText),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(false),
        child: const Text('Cancel'),
      ),
      ActionButton(
        key: const Key('fixed-save'),
        label: 'Save fees',
        expand: false,
        onPressed: _save,
      ),
    ],
  );
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({
    required this.name,
    required this.versions,
    required this.onEdit,
  });

  final String name;
  final List<FareRow> versions;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final active = versions.where((v) => v.active).firstOrNull;
    final old = versions.where((v) => !v.active).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: BCard(
        key: Key('fare-${versions.first.service}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    name,
                    style: context.bText(16, weight: FontWeight.w800),
                  ),
                ),
                if (onEdit != null)
                  TextButton.icon(
                    key: Key('fare-edit-${versions.first.service}'),
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_rounded, size: 18),
                    label: const Text('Change'),
                  ),
              ],
            ),
            if (active == null)
              Text(
                'No active fare: quotes for this service fail.',
                style: context.bText(13, color: context.colors.orangeText),
              )
            else ...[
              Text(
                'Version ${active.version}: ${active.baseFee} for the first '
                '${_km(active.baseDistanceM)}, then ${active.perKm} per km. '
                'Longest trip ${_km(active.maxDistanceM)}. The rider gets all '
                'of it.',
                style: context.bText(13),
              ),
              if (active.service == 'express')
                Text(
                  'Parcel size add-on: medium '
                  '${active.sizeAddon['medium']}, large '
                  '${active.sizeAddon['large']}.',
                  style: context.bText(13),
                ),
              const SizedBox(height: 6),
              Text(
                'Examples: 2 km ${active.feeFor(2000)} · 5 km '
                '${active.feeFor(5000)} · 10 km ${active.feeFor(10000)}',
                key: Key('fare-examples-${active.service}'),
                style: context.bText(12, color: context.colors.s500),
              ),
            ],
            if (old.isNotEmpty)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(
                  'Earlier versions (${old.length})',
                  style: context.bText(13, weight: FontWeight.w700),
                ),
                children: [
                  for (final v in old)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Version ${v.version}: ${v.baseFee} + ${v.perKm}/km',
                      ),
                      subtitle: v.createdAt == null
                          ? null
                          : Text(
                              'Made ${v.createdAt!.toLocal()}'.split('.').first,
                            ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Edit form. Pesos in, centavos out; the server re-checks every limit.
class FareEditDialog extends ConsumerStatefulWidget {
  const FareEditDialog({required this.current, super.key});

  final FareRow current;

  @override
  ConsumerState<FareEditDialog> createState() => _FareEditDialogState();
}

class _FareEditDialogState extends ConsumerState<FareEditDialog> {
  late final _base = TextEditingController(
    text: _pesos(widget.current.baseFee),
  );
  late final _baseKm = TextEditingController(
    text: (widget.current.baseDistanceM / 1000).toString(),
  );
  late final _perKm = TextEditingController(
    text: _pesos(widget.current.perKm),
  );
  late final _maxKm = TextEditingController(
    text: (widget.current.maxDistanceM / 1000).toString(),
  );
  late final _medium = TextEditingController(
    text: _pesos(widget.current.sizeAddon['medium']!),
  );
  late final _large = TextEditingController(
    text: _pesos(widget.current.sizeAddon['large']!),
  );
  final _reason = TextEditingController();
  String? _error;

  @override
  void dispose() {
    for (final c in [
      _base,
      _baseKm,
      _perKm,
      _maxKm,
      _medium,
      _large,
      _reason,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  int? _centavos(TextEditingController c) => _toCentavos(c.text);

  int? _meters(TextEditingController c) {
    final v = double.tryParse(c.text.trim());
    return v == null || v < 0 ? null : (v * 1000).round();
  }

  FareRow? _draft() {
    final base = _centavos(_base);
    final perKm = _centavos(_perKm);
    final baseM = _meters(_baseKm);
    final maxM = _meters(_maxKm);
    final medium = _centavos(_medium);
    final large = _centavos(_large);
    if ([base, perKm, baseM, maxM, medium, large].contains(null)) {
      return null;
    }
    return FareRow(
      service: widget.current.service,
      version: widget.current.version + 1,
      baseFee: Money(base!),
      baseDistanceM: baseM!,
      perKm: Money(perKm!),
      sizeAddon: {
        'small': Money.zero,
        'medium': Money(medium!),
        'large': Money(large!),
      },
      maxDistanceM: maxM!,
      active: true,
    );
  }

  Future<void> _save() async {
    final d = _draft();
    if (d == null) {
      setState(() => _error = 'Use numbers only in every box.');
      return;
    }
    if (_reason.text.trim().length < 5) {
      setState(() => _error = 'Write why the fare changes.');
      return;
    }
    try {
      await ref
          .read(adminRepositoryProvider)
          .setFare(d, reason: _reason.text.trim());
      if (mounted) Navigator.of(context).pop(true);
    } on AppFailure catch (e) {
      setState(() => _error = e.message);
    }
  }

  Widget _field(
    String key,
    String label,
    TextEditingController c, {
    String? suffix,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: TextField(
      key: Key('fare-$key'),
      controller: c,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.]'))],
      decoration: InputDecoration(labelText: label, suffixText: suffix),
      onChanged: (_) => setState(() {}),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final d = _draft();
    final express = widget.current.service == 'express';
    return AlertDialog(
      title: Text('Change ${_serviceNames[widget.current.service]} fare'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _field('base', 'Base fee', _base, suffix: '₱'),
              _field('base-km', 'Base fee covers', _baseKm, suffix: 'km'),
              _field('per-km', 'Per km after that', _perKm, suffix: '₱'),
              _field('max-km', 'Longest trip', _maxKm, suffix: 'km'),
              if (express) ...[
                _field('medium', 'Medium parcel add-on', _medium, suffix: '₱'),
                _field('large', 'Large parcel add-on', _large, suffix: '₱'),
              ],
              TextField(
                key: const Key('fare-reason'),
                controller: _reason,
                maxLength: 200,
                decoration: const InputDecoration(
                  labelText: 'Why (kept in the audit log)',
                ),
              ),
              Text(
                'The rider gets the whole delivery fee.',
                style: context.bText(12, color: context.colors.s500),
              ),
              const SizedBox(height: 4),
              if (d != null)
                Text(
                  'New examples: 2 km ${d.feeFor(2000)} · 5 km '
                  '${d.feeFor(5000)} · 10 km ${d.feeFor(10000)} '
                  '(now ${widget.current.feeFor(5000)} for 5 km)',
                  key: const Key('fare-preview'),
                  style: context.bText(12, color: context.colors.s500),
                ),
              if (_error case final e?)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    e,
                    key: const Key('fare-error'),
                    style: context.bText(13, color: context.colors.orangeText),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        ActionButton(
          key: const Key('fare-save'),
          label: 'Save new fare',
          expand: false,
          onPressed: _save,
        ),
      ],
    );
  }
}
