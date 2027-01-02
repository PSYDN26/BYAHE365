import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/data/ratings.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Rate the store after a delivered order (B365-036). Once per order; the
/// note goes only to the store and Byahe365, never on the public page.
class RateStoreCard extends ConsumerStatefulWidget {
  const RateStoreCard({required this.order, super.key});

  final Order order;

  @override
  ConsumerState<RateStoreCard> createState() => _RateStoreCardState();
}

class _RateStoreCardState extends ConsumerState<RateStoreCard> {
  final _note = TextEditingController();
  int _stars = 0;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_stars == 0) {
      setState(() => _error = 'Tap the stars first.');
      return;
    }
    setState(() => _error = null);
    try {
      await ref
          .read(ratingRepositoryProvider)
          .rate(
            widget.order.id,
            _stars,
            note: _note.text.trim().isEmpty ? null : _note.text.trim(),
          );
      ref.invalidate(myRatingProvider(widget.order.id));
      final store = widget.order.storeId;
      if (store != null) ref.invalidate(storeProvider(store));
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Widget _starsRow({required int value, ValueChanged<int>? onTap}) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 1; i <= 5; i++)
        IconButton(
          key: Key('rate-star-$i'),
          tooltip: '$i star${i == 1 ? '' : 's'}',
          visualDensity: VisualDensity.compact,
          onPressed: onTap == null ? null : () => onTap(i),
          icon: FaIcon(
            i <= value ? FA.solidStar : FA.star,
            size: 22,
            color: i <= value ? context.colors.orange : context.colors.s300,
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    if (o.status != OrderStatus.delivered || o.storeId == null) {
      return const SizedBox.shrink();
    }
    final mine = ref.watch(myRatingProvider(o.id));
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: BCard(
        key: const Key('rate-store'),
        padding: const EdgeInsets.all(14),
        child: mine.when(
          loading: () => const SizedBox(height: 48, child: LoadingView()),
          // Rating is optional: hide the card rather than show an error.
          error: (_, _) => const SizedBox.shrink(),
          data: (given) => given != null
              ? Row(
                  key: const Key('rate-done'),
                  children: [
                    Expanded(
                      child: Text(
                        'You rated this store. Thank you.',
                        style: context.bText(13, weight: FontWeight.w700),
                      ),
                    ),
                    _starsRow(value: given),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'How was the store?',
                      style: context.bText(14, weight: FontWeight.w800),
                    ),
                    _starsRow(
                      value: _stars,
                      onTap: (v) => setState(() {
                        _stars = v;
                        _error = null;
                      }),
                    ),
                    TextField(
                      key: const Key('rate-note'),
                      controller: _note,
                      maxLength: 300,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Note for the store (optional, private)',
                      ),
                    ),
                    if (_error case final e?)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          e,
                          key: const Key('rate-error'),
                          style: context.bText(
                            13,
                            color: context.colors.orangeText,
                          ),
                        ),
                      ),
                    ActionButton(
                      key: const Key('rate-send'),
                      label: 'Send rating',
                      onPressed: _send,
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
