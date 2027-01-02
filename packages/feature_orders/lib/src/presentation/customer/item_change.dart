import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/data/promotions.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/presentation/customer/store_screen.dart';
import 'package:feature_orders/src/presentation/order_routes.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// B365-069: on the order page, says whose turn it is while an order changes,
/// in the words of the person who looks at it. The customer acts from here.
class ItemChangeCard extends ConsumerStatefulWidget {
  const ItemChangeCard({required this.order, required this.role, super.key});

  final Order order;
  final AppRole? role;

  @override
  ConsumerState<ItemChangeCard> createState() => _ItemChangeCardState();
}

class _ItemChangeCardState extends ConsumerState<ItemChangeCard> {
  final IdempotencyKey _key = IdempotencyKey.generate();

  Order get _o => widget.order;

  /// The one change is precious, so the store is asked first.
  Future<void> _replace() async {
    final choose = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ask the store first'),
        content: const Text(
          'You can change this order only ONE time. Chat with the store or '
          'call them to know what they have now. Then choose your items, and '
          'the store finishes your order.',
        ),
        actions: [
          TextButton(
            key: const Key('change-ask-store'),
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Chat with the store'),
          ),
          FilledButton(
            key: const Key('change-choose'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('I asked. Choose items'),
          ),
        ],
      ),
    );
    if (choose == null || !mounted) return;
    unawaited(
      context.push(
        choose ? OrderPaths.changeItems(_o.id) : OrderPaths.chat(_o.id),
      ),
    );
  }

  Future<void> _keep() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Continue without it?'),
        content: Text(
          'Your order goes on with the other items for '
          '${_o.itemsTotal.format()}. You cannot add items after this.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Go back'),
          ),
          FilledButton(
            key: const Key('change-keep-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (!(ok ?? false) || !mounted) return;
    try {
      await ref
          .read(orderRepositoryProvider)
          .sendItemChange(key: _key, orderId: _o.id);
      ref.invalidate(orderProvider(_o.id));
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
      ref.invalidate(orderProvider(_o.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final customer = widget.role == AppRole.customer;
    final merchant = widget.role == AppRole.merchant;
    final names = [for (final i in _o.missingItems) i.name].join(', ');
    final until = _o.changeUntil == null
        ? 'soon'
        : 'by ${TimeOfDay.fromDateTime(_o.changeUntil!.toLocal()).format(context)}';
    final nothingLeft = _o.availableItems.isEmpty;

    if (_o.customerChoosing) {
      if (!customer) {
        return _TurnCard(
          key: const Key('change-wait-customer'),
          icon: FontAwesomeIcons.hourglassHalf,
          title: 'Waiting for the customer',
          text:
              'Not available: $names. The customer answers $until. They can '
              'replace it one time.'
              '${merchant ? ' They may chat or call to ask what you have. '
                        'Accept shows here after they answer.' : ''}',
        );
      }
      return _TurnCard(
        key: const Key('change-your-turn'),
        icon: FontAwesomeIcons.circleExclamation,
        title: 'Your turn: $names not available',
        text: nothingLeft
            ? 'Choose other items $until. Without an answer the order is '
                  'cancelled.'
            : 'Replace it, add other items, or continue without it. Answer '
                  '$until. Without an answer, your order continues without '
                  'it.',
        children: [
          ActionButton(
            key: const Key('change-replace'),
            label: 'Replace or add items',
            onPressed: _replace,
          ),
          if (!nothingLeft) ...[
            const SizedBox(height: 8),
            ActionButton(
              key: const Key('change-keep'),
              label: 'Continue without it',
              variant: ActionButtonVariant.outline,
              onPressed: _keep,
            ),
          ],
        ],
      );
    }
    if (_o.storeChecking) {
      // The merchant works in NewItemsCheck.
      if (merchant) return const SizedBox.shrink();
      return _TurnCard(
        key: const Key('change-wait-store'),
        icon: FontAwesomeIcons.hourglassHalf,
        title: 'The store is checking the new items',
        text: customer
            ? 'You do not need to do anything. We tell you when the store '
                  'accepts. Your one change is used.'
            : 'The store confirms the new items and accepts the order next.',
      );
    }
    if (_o.status == OrderStatus.placed) {
      return _TurnCard(
        key: const Key('change-done'),
        icon: FontAwesomeIcons.circleCheck,
        calm: true,
        title: 'The order continues without: $names',
        text: merchant
            ? 'Your turn: accept or decline the order.'
            : 'The store accepts it next.',
      );
    }
    if (!_o.status.isActive) return const SizedBox.shrink();
    final refund = _o.storeRefund;
    return _TurnCard(
      key: const Key('change-final'),
      icon: FontAwesomeIcons.circleCheck,
      calm: true,
      title: 'The items are final',
      text: switch (widget.role) {
        AppRole.deliveryRider =>
          'The customer and the store changed the items before you got this '
              'job. The list and the cash below are correct.',
        _ when refund.centavos > 0 =>
          customer
              ? 'You paid the store more than the new total. The store '
                    'returns ${refund.format()} to you directly.'
              : 'The customer paid more than the new total. The store '
                    'returns ${refund.format()} to the customer directly.',
        _ => 'The list and the cash below are correct.',
      },
    );
  }
}

class _TurnCard extends StatelessWidget {
  const _TurnCard({
    required this.icon,
    required this.title,
    required this.text,
    this.children = const [],
    this.calm = false,
    super.key,
  });

  final FaIconData icon;
  final String title;
  final String text;
  final List<Widget> children;

  /// Green instead of orange: nobody has to act.
  final bool calm;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ink = calm ? c.green : c.warmText;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: calm ? c.okSoft : c.warmSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: calm ? c.okLine : c.warmLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: FaIcon(icon, size: 16, color: calm ? ink : c.orangeText),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: context.bText(
                        14,
                        weight: FontWeight.w800,
                        color: ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      text,
                      style: context.bText(13, color: ink, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (children.isNotEmpty) const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }
}

/// The customer picks new items from the same store, sees the new total, and
/// sends them. This is possible one time per order.
class ItemChangeScreen extends ConsumerStatefulWidget {
  const ItemChangeScreen({required this.orderId, super.key});

  final String orderId;

  @override
  ConsumerState<ItemChangeScreen> createState() => _ItemChangeScreenState();
}

class _ItemChangeScreenState extends ConsumerState<ItemChangeScreen> {
  final _qty = <String, int>{};
  IdempotencyKey _key = IdempotencyKey.generate();

  int get _count => _qty.values.fold(0, (n, q) => n + q);

  void _step(String id, int by) => setState(() {
    final q = ((_qty[id] ?? 0) + by).clamp(0, CartNotifier.maxQty);
    q == 0 ? _qty.remove(id) : _qty[id] = q;
    _key = IdempotencyKey.generate();
  });

  void _back() => context.canPop()
      ? context.pop()
      : context.go(OrderPaths.order(widget.orderId));

  Future<void> _review(Order order, Menu menu) async {
    final repo = ref.read(orderRepositoryProvider);
    final items = [
      for (final e in _qty.entries) (menuItemId: e.key, qty: e.value),
    ];
    try {
      final price = await repo.previewItemChange(order.id, items);
      if (!mounted) return;
      final send = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Send this change?'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final i in order.availableItems)
                  Text('${i.qty}× ${i.name}'),
                for (final m in menu.items)
                  if (_qty[m.id] case final int q)
                    Text(
                      '$q× ${m.name}  (new)',
                      style: bText(14, weight: FontWeight.w800),
                    ),
                const Divider(height: 20),
                MoneyRow('Items total', price.itemsTotal),
                MoneyRow(
                  order.isPickup ? 'Pick-up fee' : 'Delivery and fixed fees',
                  order.fees,
                ),
                if (order.deposit.centavos > 0)
                  MoneyRow('Already paid to the store', order.deposit),
                if (price.storeRefund.centavos > 0)
                  MoneyRow('The store returns to you', price.storeRefund),
                MoneyRow(
                  order.isPickup
                      ? 'Cash to pay at the store'
                      : 'Cash to pay the rider',
                  price.cashDue,
                  bold: true,
                ),
                const SizedBox(height: 8),
                Text(
                  'You can send only ONE change. The store checks it and '
                  'then your order is final.',
                  style: bText(
                    12,
                    weight: FontWeight.w700,
                    color: BColors.orangeText,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Go back'),
            ),
            FilledButton(
              key: const Key('change-send'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Send to the store'),
            ),
          ],
        ),
      );
      if (!(send ?? false) || !mounted) return;
      await repo.sendItemChange(
        key: _key,
        orderId: order.id,
        items: items,
        expected: price.itemsTotal,
      );
      ref.invalidate(orderProvider(order.id));
      if (mounted) _back();
    } on RejectedFailure catch (e) {
      // Nothing was sent: the menu or the order changed in the meantime.
      _key = IdempotencyKey.generate();
      if (mounted) showFailure(context, e);
      ref
        ..invalidate(orderProvider(order.id))
        ..invalidate(menuProvider(order.storeId!));
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = ref.watch(orderProvider(widget.orderId));
    final o = order.value;
    final menu = o?.storeId == null
        ? null
        : ref.watch(menuProvider(o!.storeId!));
    final open = o != null && o.customerChoosing;
    return Scaffold(
      backgroundColor: BColors.s50,
      bottomNavigationBar: open && menu?.value != null && _count > 0
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: ActionButton(
                  key: const Key('change-review'),
                  label: 'Review $_count new ${_count == 1 ? 'item' : 'items'}',
                  onPressed: () => _review(o, menu!.value!),
                ),
              ),
            )
          : null,
      body: SafeArea(
        child: Column(
          children: [
            PageHead(
              'Replace or add items',
              subtitle: o == null ? null : '#${o.code}',
              onBack: _back,
            ),
            Expanded(
              child: switch ((order, menu)) {
                (AsyncError(:final error), _) => ErrorView(
                  message: failureText(error, 'Could not load this order.'),
                  onRetry: () async =>
                      ref.invalidate(orderProvider(widget.orderId)),
                ),
                (AsyncValue(value: final _?), _) when !open => EmptyView(
                  icon: Icons.check_circle_outline_rounded,
                  title: 'This order can no longer be changed',
                  message: 'Open the order to see what happens next.',
                  actionLabel: 'Back to the order',
                  onAction: () async => _back(),
                ),
                (_, AsyncError(:final error)) => ErrorView(
                  message: failureText(error, 'Could not load the menu.'),
                  onRetry: () async =>
                      ref.invalidate(menuProvider(o!.storeId!)),
                ),
                (_, AsyncValue(value: final m?)) => _items(o!, m),
                _ => const LoadingView(),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _items(Order o, Menu menu) {
    final missing = {for (final i in o.missingItems) i.menuItemId};
    final promos = ref.watch(storePromosProvider(o.storeId!)).value ?? const [];
    final sections = [
      for (final (title, items) in menu.sections)
        (
          title,
          [
            for (final i in items)
              if (i.isAvailable && !missing.contains(i.id)) i,
          ],
        ),
    ].where((s) => s.$2.isNotEmpty).toList();
    return ListView(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: _TurnCard(
            icon: FontAwesomeIcons.circleExclamation,
            title: 'You can send only one change',
            text:
                'Not available: '
                '${[for (final i in o.missingItems) i.name].join(', ')}. '
                'Ask the store what they have before you choose.',
            children: [
              ActionButton(
                label: 'Chat with the store',
                variant: ActionButtonVariant.outline,
                onPressed: () async => context.push(OrderPaths.chat(o.id)),
              ),
            ],
          ),
        ),
        if (sections.isEmpty)
          Padding(
            padding: const EdgeInsets.all(BSpace.xl),
            child: Text(
              'The store has no other items right now.',
              textAlign: TextAlign.center,
              style: bText(13, color: BColors.s500),
            ),
          ),
        for (final (title, items) in sections) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Eyebrow(title),
          ),
          for (final i in items)
            MenuItemRow(
              key: Key('change-item-${i.id}'),
              item: i,
              percent: autoPercentFor(i.id, promos),
              qty: _qty[i.id] ?? 0,
              canOrder: true,
              onAdd: () async => _step(i.id, 1),
              onRemove: () => _step(i.id, -1),
            ),
        ],
        const SizedBox(height: 24),
      ],
    );
  }
}
