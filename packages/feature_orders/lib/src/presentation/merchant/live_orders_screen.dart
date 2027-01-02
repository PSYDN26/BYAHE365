import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/presentation/customer/order_screen.dart';
import 'package:feature_orders/src/presentation/merchant/auto_accept_switch.dart';
import 'package:feature_orders/src/presentation/order_routes.dart';
import 'package:feature_orders/src/presentation/order_times.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Merchant live orders (POS layout on wide screens: list | workspace).
/// New orders blink until accepted (D26). No pop-ups.
class LiveOrdersView extends ConsumerStatefulWidget {
  const LiveOrdersView({super.key});

  @override
  ConsumerState<LiveOrdersView> createState() => _LiveOrdersViewState();
}

class _LiveOrdersViewState extends ConsumerState<LiveOrdersView> {
  String? _selected;
  Timer? _approval;

  @override
  void initState() {
    super.initState();
    // While the store waits for approval, look again so that the POS opens
    // by itself once the store is live.
    _approval = Timer.periodic(const Duration(seconds: 30), (_) {
      final s = ref.read(myStoreProvider).value;
      if (s != null && s.status != StoreStatus.live) {
        ref.invalidate(myStoreProvider);
      }
    });
  }

  @override
  void dispose() {
    _approval?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(myStoreProvider);
    return store.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: failureText(e, 'Could not load your store.'),
        onRetry: () async => ref.invalidate(myStoreProvider),
      ),
      data: (s) {
        if (s == null) {
          return EmptyView(
            icon: Icons.storefront_rounded,
            title: 'Set up your store',
            message: 'Add your store name and location to start.',
            actionLabel: 'Set up store',
            onAction: () async {
              await context.push(OrderPaths.storeSetup);
              ref.invalidate(myStoreProvider);
            },
          );
        }
        if (s.status != StoreStatus.live) {
          return EmptyView(
            icon: Icons.hourglass_top_rounded,
            title: s.status == StoreStatus.paused
                ? 'Your store is paused'
                : 'Your store is waiting for approval',
            message: s.status == StoreStatus.paused
                ? 'You can edit your menu. Orders start when the store is live.'
                : 'Your merchant account is approved. Byahe365 still checks '
                      'your store name and location before it goes live. '
                      'Add your menu now.',
            actionLabel: 'Edit menu',
            onAction: () async => context.push(OrderPaths.menuEditor),
          );
        }
        return _Board(
          store: s,
          selected: _selected,
          onSelect: (id) => setState(() => _selected = id),
        );
      },
    );
  }
}

class _Board extends ConsumerWidget {
  const _Board({
    required this.store,
    required this.selected,
    required this.onSelect,
  });

  final Store store;
  final String? selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(storeOrdersProvider(store.id));
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return orders.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: failureText(e, 'Could not load orders.'),
        onRetry: () async => ref.invalidate(storeOrdersProvider(store.id)),
      ),
      data: (list) {
        bool isNew(Order o) =>
            o.status == OrderStatus.placed ||
            o.status == OrderStatus.awaitingDeposit;
        final fresh = list.where(isNew).toList();
        final working = list.where((o) => !isNew(o)).toList();
        Widget tile(Order o) => _OrderTile(
          order: o,
          selected: o.id == selected,
          onTap: () => wide
              ? onSelect(o.id)
              : unawaited(context.push(OrderPaths.order(o.id))),
        );
        final listView = Material(
          color: Colors.white,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: BColors.s100)),
                ),
                child: Row(
                  children: [
                    const FaIcon(
                      FontAwesomeIcons.cashRegister,
                      size: 15,
                      color: BColors.green,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Live orders',
                      style: bText(16, weight: FontWeight.w900),
                    ),
                    Expanded(child: Center(child: AutoAcceptSwitch(store))),
                    if (fresh.any((o) => !o.customerChoosing)) ...[
                      const FaIcon(
                        FontAwesomeIcons.volumeHigh,
                        size: 12,
                        color: BColors.orangeText,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Ringing',
                        style: bText(
                          11,
                          weight: FontWeight.w800,
                          color: BColors.orangeText,
                        ),
                      ),
                    ] else
                      Text(
                        fresh.isEmpty
                            ? 'All accepted'
                            : 'Customer\nis choosing',
                        textAlign: TextAlign.right,
                        style: bText(
                          11,
                          weight: FontWeight.w700,
                          color: BColors.s400,
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async =>
                      ref.invalidate(storeOrdersProvider(store.id)),
                  child: ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      _SectionHead(
                        'New · tap Accept to stop the alert',
                        fresh.length,
                      ),
                      if (fresh.isEmpty) const _Quiet('No new orders'),
                      for (final o in fresh) tile(o),
                      const SizedBox(height: 10),
                      _SectionHead('In progress', working.length),
                      if (working.isEmpty) const _Quiet('Nothing in progress'),
                      for (final o in working) tile(o),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
        if (!wide) return listView;
        Order? current;
        for (final o in list) {
          if (o.id == selected) current = o;
        }
        return Row(
          children: [
            SizedBox(width: 360, child: listView),
            const VerticalDivider(width: 1, color: BColors.s200),
            Expanded(
              child: current == null
                  ? const EmptyView(
                      icon: Icons.touch_app_rounded,
                      title: 'Pick an order',
                      message: 'Open an order from the list to work on it.',
                    )
                  : OrderDetail(
                      key: ValueKey(current.id),
                      order: current,
                      merchantTools: current.status == OrderStatus.placed
                          ? StoreItemTools(order: current)
                          : null,
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _OrderTile extends StatefulWidget {
  const _OrderTile({
    required this.order,
    required this.selected,
    required this.onTap,
  });

  final Order order;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_OrderTile> createState() => _OrderTileState();
}

class _OrderTileState extends State<_OrderTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _blink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  bool get _isNew =>
      widget.order.status == OrderStatus.placed &&
      !widget.order.customerChoosing;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_OrderTile old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (_isNew && !_blink.isAnimating) {
      _blink.repeat(reverse: true);
    } else if (!_isNew && _blink.isAnimating) {
      _blink
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final age = DateTime.now().difference(o.placedAt).inMinutes;
    final count = o.availableItems.fold(0, (n, i) => n + i.qty);
    final itemsText = [
      for (final i in o.availableItems) '${i.qty}× ${i.name}',
    ].join(', ');
    return AnimatedBuilder(
      animation: _blink,
      builder: (context, child) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: _isNew
              ? Color.lerp(
                  const Color(0xFFFFEDD5),
                  const Color(0xFFFED7AA),
                  _blink.value,
                )
              : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: widget.selected
                ? BColors.green
                : (_isNew ? BColors.orange : BColors.s200),
            width: widget.selected ? 2 : 1.5,
          ),
        ),
        child: child,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: widget.onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (_isNew) ...[
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: BColors.orange,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        '#${o.code}',
                        style: bText(14, weight: FontWeight.w900),
                      ),
                    ),
                    StatusChip(o.status, label: o.statusText()),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '$count ${count == 1 ? 'item' : 'items'} · $age min ago',
                  style: bText(11, color: BColors.s500),
                ),
                if (itemsText.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    itemsText,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: bText(12, color: BColors.s700),
                  ),
                ],
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    Tag(o.itemsTotal.format(), size: 10),
                    if (o.autoAccepted && o.status == OrderStatus.accepted)
                      const Tag('Auto accepted', size: 10),
                    if (o.isPickup)
                      const Tag(
                        'Customer pick-up',
                        background: BColors.okBg,
                        foreground: BColors.okText,
                        size: 10,
                      ),
                    if (o.isCooking) KitchenTime(o.readyDueAt!),
                    if (o.deposit.centavos > 0)
                      Tag(
                        o.status == OrderStatus.awaitingDeposit
                            ? 'Deposit ${o.deposit.format()} · waiting'
                            : 'Deposit OK',
                        background: o.status == OrderStatus.awaitingDeposit
                            ? const Color(0xFFFEF3C7)
                            : BColors.okBg,
                        foreground: o.status == OrderStatus.awaitingDeposit
                            ? const Color(0xFF92400E)
                            : BColors.okText,
                        size: 10,
                      ),
                    if (o.ifMissing == IfMissing.callMe)
                      const Tag(
                        'Call me if missing',
                        background: Color(0xFFEFF6FF),
                        foreground: Color(0xFF1D4ED8),
                        size: 10,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionHead extends StatelessWidget {
  const _SectionHead(this.title, this.count);

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title.toUpperCase(),
            style: bText(
              10,
              weight: FontWeight.w800,
              color: BColors.s500,
              letterSpacing: 0.6,
            ),
          ),
        ),
        Tag(
          '$count',
          background: BColors.s100,
          foreground: BColors.s700,
          size: 10,
        ),
      ],
    ),
  );
}

class _Quiet extends StatelessWidget {
  const _Quiet(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: bText(12, color: BColors.s400),
    ),
  );
}

/// Before Accept: mark missing items, wait for the customer, or check the
/// items the customer chose (B365-069).
class StoreItemTools extends StatelessWidget {
  const StoreItemTools({required this.order, super.key});

  final Order order;

  @override
  Widget build(BuildContext context) => order.storeChecking
      ? NewItemsCheck(order: order)
      : order.customerChoosing
      // The card "Waiting for the customer" is on the order (ItemChangeCard).
      ? const SizedBox.shrink()
      : MissingItemsPicker(order: order);
}

/// The store checks the customer's new items and accepts in the same step.
class NewItemsCheck extends ConsumerStatefulWidget {
  const NewItemsCheck({required this.order, super.key});

  final Order order;

  @override
  ConsumerState<NewItemsCheck> createState() => _NewItemsCheckState();
}

class _NewItemsCheckState extends ConsumerState<NewItemsCheck> {
  final _out = <String>{};
  int? _prep;
  IdempotencyKey _key = IdempotencyKey.generate();

  bool get _needsPrep => widget.order.needsPrepTime;

  Future<void> _confirm() async {
    if (_needsPrep && !await confirmPrepTime(context, widget.order, _prep!)) {
      return;
    }
    if (!mounted) return;
    try {
      await ref
          .read(orderRepositoryProvider)
          .confirmNewItems(
            key: _key,
            orderId: widget.order.id,
            missingItemIds: _out.toList(),
            prepMinutes: _needsPrep ? _prep : null,
          );
    } on RejectedFailure catch (e) {
      _key = IdempotencyKey.generate();
      if (mounted) showFailure(context, e);
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
      return;
    }
    ref.invalidate(orderProvider(widget.order.id));
  }

  @override
  Widget build(BuildContext context) {
    final items = [...widget.order.availableItems]
      ..sort((a, b) => (a.addedLater ? 0 : 1).compareTo(b.addedLater ? 0 : 1));
    final kept = items.where((i) => !_out.contains(i.id));
    final total = kept.fold(Money.zero, (m, i) => m + i.total);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: BCard(
        color: BColors.cream,
        border: BColors.orange,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Your turn: check the new items',
              style: bText(14, weight: FontWeight.w800),
            ),
            const SizedBox(height: 2),
            Text(
              'Switch off anything you do not have. It is removed, and the '
              'customer cannot choose again.',
              style: bText(12, color: BColors.s700, height: 1.4),
            ),
            for (final i in items)
              SwitchListTile(
                key: Key('have-${i.id}'),
                contentPadding: EdgeInsets.zero,
                value: !_out.contains(i.id),
                title: Text(
                  '${i.qty}× ${i.name}${i.addedLater ? '  (new)' : ''}',
                ),
                subtitle: Text(
                  _out.contains(i.id)
                      ? 'Not available, will be removed'
                      : 'Available',
                ),
                onChanged: (have) => setState(() {
                  have ? _out.remove(i.id) : _out.add(i.id);
                  _key = IdempotencyKey.generate();
                }),
              ),
            MoneyRow('Items total', total, bold: true),
            const SizedBox(height: 8),
            if (kept.isEmpty)
              Text(
                'Nothing is left. Decline the order instead.',
                style: bText(12, color: BColors.danger),
              )
            else ...[
              if (_needsPrep) ...[
                PrepTimeField(
                  pickup: widget.order.isPickup,
                  onChanged: (m) => setState(() {
                    _prep = m;
                    _key = IdempotencyKey.generate();
                  }),
                ),
                const SizedBox(height: 8),
              ],
              ActionButton(
                key: const Key('confirm-new-items'),
                label: 'Confirm items and accept order',
                onPressed: _needsPrep && _prep == null ? null : _confirm,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// D24: before Accept, the merchant ticks items that are not available.
class MissingItemsPicker extends ConsumerStatefulWidget {
  const MissingItemsPicker({required this.order, super.key});

  final Order order;

  @override
  ConsumerState<MissingItemsPicker> createState() => _MissingItemsPickerState();
}

class _MissingItemsPickerState extends ConsumerState<MissingItemsPicker> {
  final _picked = <String>{};

  /// The customer already had their one change.
  bool get _used => widget.order.changeTurn == ChangeTurn.done;
  IdempotencyKey _key = IdempotencyKey.generate();

  Future<void> _save() async {
    final names = [
      for (final i in widget.order.items)
        if (_picked.contains(i.id)) i.name,
    ].join(', ');
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Not available: $names?'),
        content: Text(
          _used
              ? 'It is removed from the order and the customer is told. They '
                    'cannot choose again.'
              : 'The customer is told now. They have a few minutes to replace '
                    'it one time, and they may chat or call you first. You '
                    'can accept after they answer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Go back'),
          ),
          FilledButton(
            key: const Key('missing-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Tell the customer'),
          ),
        ],
      ),
    );
    if (!(ok ?? false) || !mounted) return;
    try {
      final total = await ref
          .read(orderRepositoryProvider)
          .markItemsUnavailable(
            key: _key,
            orderId: widget.order.id,
            orderItemIds: _picked.toList(),
          );
      _key = IdempotencyKey.generate();
      if (!mounted) return;
      setState(_picked.clear);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Updated. New items total: ${total.format()}')),
      );
      ref.invalidate(orderProvider(widget.order.id));
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.order.items.where((i) => i.isAvailable).toList();
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: BCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Any item not available?',
              style: bText(14, weight: FontWeight.w800),
            ),
            if (widget.order.ifMissing == IfMissing.callMe)
              Text(
                'The customer asked you to call first.',
                style: bText(12, color: BColors.orangeText),
              ),
            for (final i in items)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _picked.contains(i.id),
                title: Text('${i.qty}× ${i.name}'),
                onChanged: (v) => setState(
                  () => (v ?? false) ? _picked.add(i.id) : _picked.remove(i.id),
                ),
              ),
            ActionButton(
              label: 'Mark not available',
              variant: ActionButtonVariant.outline,
              onPressed: _picked.isEmpty ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}
