import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_maps/byahe_maps.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/domain/store_move.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

bool _wasLive(Store s) =>
    s.status == StoreStatus.live || s.status == StoreStatus.paused;

/// Merchant: the store's address and pin, and the way to move it (B365-070).
/// A live store keeps its old address until staff approve the new one.
class StoreAddressSection extends ConsumerWidget {
  const StoreAddressSection({required this.store, super.key});

  final Store store;

  Future<void> _open(BuildContext context, StoreAddress a) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => MoveStoreScreen(store: store, address: a),
        ),
      );

  Future<void> _takeBack(BuildContext context, WidgetRef ref, String id) async {
    try {
      await ref.read(storeRepositoryProvider).cancelStoreMove(id);
    } on AppFailure catch (e) {
      if (context.mounted) showFailure(context, e);
    }
    // Also after a refusal: staff may have decided in the meantime.
    ref
      ..invalidate(myStoreAddressProvider(store.id))
      ..invalidate(myStoreProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final address = ref.watch(myStoreAddressProvider(store.id));
    final small = context.bText(12, color: context.colors.s500);
    return address.when(
      loading: () => const SizedBox(height: 80, child: LoadingView()),
      error: (e, _) => ErrorView(
        message: failureText(e, 'Could not load the store address.'),
        onRetry: () async => ref.invalidate(myStoreAddressProvider(store.id)),
      ),
      data: (a) {
        final move = a.move;
        final waiting = move?.status == StoreMoveStatus.pending;
        return Column(
          key: const Key('store-address'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SpotView(a.now),
            const SizedBox(height: 12),
            if (move != null && waiting) ...[
              Container(
                key: const Key('store-move-waiting'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: context.colors.cream,
                  borderRadius: BorderRadius.circular(BRadius.control),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Move waiting for Byahe365 approval',
                      style: context.bText(
                        13,
                        weight: FontWeight.w800,
                        color: context.colors.orangeText,
                      ),
                    ),
                    Text(
                      'Customers and riders still see the address above. '
                      'We can approve it only when you have no open orders.',
                      style: small,
                    ),
                    const SizedBox(height: 8),
                    _SpotView(move.to),
                    const SizedBox(height: 4),
                    Text('Reason: ${move.reason}', style: small),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              ActionButton(
                key: const Key('store-move-cancel'),
                label: 'Take back this request',
                variant: ActionButtonVariant.outline,
                onPressed: () => _takeBack(context, ref, move.id),
              ),
            ] else ...[
              if (move?.status == StoreMoveStatus.rejected) ...[
                Text(
                  'Your last move was not approved. '
                  'Reason: ${move!.reviewNote ?? '-'}',
                  key: const Key('store-move-rejected'),
                  style: context.bText(12, color: context.colors.orangeText),
                ),
                const SizedBox(height: 8),
              ],
              ActionButton(
                key: const Key('store-move-open'),
                label: _wasLive(store) ? 'Move my store' : 'Change address',
                variant: ActionButtonVariant.outline,
                icon: Icons.edit_location_alt_rounded,
                onPressed: () => _open(context, a),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _SpotView extends StatelessWidget {
  const _SpotView(this.spot);

  final StoreSpot spot;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(spot.street, style: context.bText(14, weight: FontWeight.w700)),
      Text(
        spot.place,
        style: context.bText(12, color: context.colors.s500),
      ),
      const SizedBox(height: 8),
      PinPreview(
        key: ValueKey((spot.lat, spot.lng)),
        point: LatLng(spot.lat, spot.lng),
      ),
    ],
  );
}

/// New address, pin and reason. Sent to staff, or saved at once when the
/// store was never live (the store review checks it then).
class MoveStoreScreen extends ConsumerStatefulWidget {
  const MoveStoreScreen({
    required this.store,
    required this.address,
    super.key,
  });

  final Store store;
  final StoreAddress address;

  @override
  ConsumerState<MoveStoreScreen> createState() => _MoveStoreScreenState();
}

class _MoveStoreScreenState extends ConsumerState<MoveStoreScreen> {
  final _form = GlobalKey<FormState>();
  late final _place = PinnedAddressController(
    street: widget.address.now.street,
    barangayCode: widget.address.barangayCode,
    pin: LatLng(widget.address.now.lat, widget.address.now.lng),
  );
  final _reason = TextEditingController();

  bool get _needsApproval => _wasLive(widget.store);

  @override
  void dispose() {
    _place.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    final problem = await _place.problemBeforeSave();
    if (!mounted) return;
    if (problem != null) {
      showFailure(context, RejectedFailure(problem));
      return;
    }
    try {
      final waits = await ref
          .read(storeRepositoryProvider)
          .requestStoreMove(
            widget.store.id,
            barangayCode: _place.barangayCode!,
            street: _place.street.text.trim(),
            lat: _place.pin!.latitude,
            lng: _place.pin!.longitude,
            reason: _needsApproval ? _reason.text.trim() : null,
          );
      ref
        ..invalidate(myStoreAddressProvider(widget.store.id))
        ..invalidate(myStoreProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            waits
                ? 'Sent. Your old address stays until we approve the move.'
                : 'Address saved.',
          ),
        ),
      );
      Navigator.of(context).pop();
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_needsApproval ? 'Move my store' : 'Change address'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.all(BSpace.lg),
              children: [
                Text(
                  _needsApproval
                      ? 'Send the new address. Your old address stays in use '
                            'until Byahe365 approves the move. Orders that are '
                            'still open must be finished first.'
                      : 'Fix the address or the pin before we review your '
                            'store.',
                  style: context.bText(13, color: context.colors.s500),
                ),
                const SizedBox(height: BSpace.md),
                PinnedAddressFields(
                  controller: _place,
                  pinTitle: 'Pin the new spot',
                  pinHint: 'Drop a pin so riders find your store.',
                  streetLabel: 'Street, building',
                ),
                if (_needsApproval) ...[
                  const SizedBox(height: BSpace.sm),
                  TextFormField(
                    key: const Key('store-move-reason'),
                    controller: _reason,
                    maxLength: 300,
                    maxLines: 2,
                    validator: (v) => (v ?? '').trim().length < 3
                        ? 'Please write the reason.'
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Why are you moving?',
                      hintText: 'We moved to a bigger place on Jan 5',
                    ),
                  ),
                ],
                const SizedBox(height: BSpace.lg),
                ActionButton(
                  key: const Key('store-move-send'),
                  label: _needsApproval ? 'Send for approval' : 'Save address',
                  onPressed: _send,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
