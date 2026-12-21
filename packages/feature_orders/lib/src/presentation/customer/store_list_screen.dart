import 'dart:async';

import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/presentation/order_routes.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// List of live stores of one kind. Used as a tab body or a full screen.
class StoreList extends ConsumerWidget {
  const StoreList({required this.kind, super.key});

  final StoreKind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stores = ref.watch(liveStoresProvider(kind));
    final icon = kind == StoreKind.pasalubong
        ? Icons.card_giftcard_rounded
        : Icons.restaurant_rounded;
    return stores.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: failureText(e, 'Could not load stores.'),
        onRetry: () async => ref.invalidate(liveStoresProvider(kind)),
      ),
      data: (list) => list.isEmpty
          ? EmptyView(
              icon: icon,
              title: 'No stores yet',
              message: 'Stores in your area will show here soon.',
            )
          : RefreshIndicator(
              onRefresh: () async => ref.invalidate(liveStoresProvider(kind)),
              child: ListView.separated(
                padding: const EdgeInsets.all(BSpace.lg),
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(height: BSpace.md),
                itemBuilder: (context, i) => _StoreCard(list[i], icon: icon),
              ),
            ),
    );
  }
}

class StoreListScreen extends StatelessWidget {
  const StoreListScreen({required this.kind, super.key});

  final StoreKind kind;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(kind == StoreKind.pasalubong ? 'Pasalubong' : 'Food'),
    ),
    body: StoreList(kind: kind),
  );
}

class _StoreCard extends StatelessWidget {
  const _StoreCard(this.store, {required this.icon});

  final Store store;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final rating = store.ratingAvg;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => unawaited(context.push(OrderPaths.store(store.id))),
        child: Padding(
          padding: const EdgeInsets.all(BSpace.md),
          child: Row(
            children: [
              Photo(store.logoUrl ?? store.coverUrl, size: 72, icon: icon),
              const SizedBox(width: BSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      store.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      store.street,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: BColors.muted),
                    ),
                    const SizedBox(height: BSpace.xs),
                    Row(
                      children: [
                        if (rating != null) ...[
                          const Icon(
                            Icons.star_rounded,
                            size: 16,
                            color: BColors.orange,
                          ),
                          Text(
                            ' ${rating.toStringAsFixed(1)} (${store.ratingCount})',
                          ),
                          const SizedBox(width: BSpace.md),
                        ],
                        const Icon(
                          Icons.schedule_rounded,
                          size: 16,
                          color: BColors.muted,
                        ),
                        Text(' ${store.prepMinutes} min'),
                        if (!store.acceptingOrders) ...[
                          const SizedBox(width: BSpace.md),
                          const Text(
                            'Closed',
                            style: TextStyle(
                              color: BColors.danger,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
