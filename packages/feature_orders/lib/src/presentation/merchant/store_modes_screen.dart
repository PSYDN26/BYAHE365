import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/data/store_modes.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/presentation/chat_screen.dart';
import 'package:feature_orders/src/presentation/order_routes.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

String _ago(DateTime? t) {
  if (t == null) return 'some time ago';
  final d = DateTime.now().difference(t.toLocal());
  if (d.inMinutes < 1) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}

/// Opens in POS (or the mode this device holds) through [builder]. The mode
/// picker shows after Change mode or while POS is in use elsewhere.
/// Checks every minute that no other device took the mode over.
class StoreModeGate extends ConsumerStatefulWidget {
  const StoreModeGate({
    required this.builder,
    this.onLogOut,
    this.checkEvery = const Duration(minutes: 1),
    super.key,
  });

  final Widget Function(BuildContext context, StoreMode mode) builder;
  final VoidCallback? onLogOut;
  final Duration checkEvery;

  @override
  ConsumerState<StoreModeGate> createState() => _StoreModeGateState();
}

class _StoreModeGateState extends ConsumerState<StoreModeGate> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      widget.checkEvery,
      (_) => unawaited(ref.read(storeModeProvider.notifier).check()),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mode = ref.watch(storeModeProvider);
    return mode.when(
      loading: () => const Scaffold(body: LoadingView()),
      error: (e, _) => Scaffold(
        body: ErrorView(
          message: failureText(e, 'Could not check this device.'),
          onRetry: () async => ref
            ..invalidate(myStoreProvider)
            ..invalidate(storeModeProvider),
        ),
      ),
      data: (m) => m == null
          ? ModePicker(onLogOut: widget.onLogOut)
          : widget.builder(context, m),
    );
  }
}

/// Pick how this device is used. Each mode can be open on one device.
class ModePicker extends ConsumerStatefulWidget {
  const ModePicker({this.onLogOut, super.key});

  final VoidCallback? onLogOut;

  @override
  ConsumerState<ModePicker> createState() => _ModePickerState();
}

class _ModePickerState extends ConsumerState<ModePicker> {
  final _name = TextEditingController();
  StoreMode? _busy;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick(StoreMode mode, {bool takeOver = false}) async {
    setState(() {
      _busy = mode;
      _error = null;
    });
    try {
      final r = await ref
          .read(storeModeProvider.notifier)
          .claim(
            mode,
            label: _name.text.trim().isEmpty
                ? '${mode.label} device'
                : _name.text.trim(),
            takeOver: takeOver,
          );
      if (r is ModeTaken && mounted) {
        setState(() => _busy = null);
        final move = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text('${mode.label} is open on another device'),
            content: Text(
              '"${r.label}" has ${mode.label} mode, last seen '
              '${_ago(r.seenAt)}. Only one device can hold it. Move it to '
              'this device? The other device goes back to this screen.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Keep it there'),
              ),
              FilledButton(
                key: const Key('mode-take-over'),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Move it here'),
              ),
            ],
          ),
        );
        if (move ?? false) await _pick(mode, takeOver: true);
      }
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final notice = ref.watch(storeModeNoticeProvider);
    return Scaffold(
      backgroundColor: BColors.bg,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(BSpace.lg),
            children: [
              Text(
                'How will you use this device?',
                style: bText(22, weight: FontWeight.w900),
              ),
              const SizedBox(height: 4),
              Text(
                'One account for your store. Each mode can be open on one '
                'device at a time. You can change it later.',
                style: bText(13, color: BColors.s500),
              ),
              if (notice != null) ...[
                const SizedBox(height: BSpace.md),
                BCard(
                  key: const Key('mode-notice'),
                  color: BColors.cream,
                  border: BColors.orange,
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    notice,
                    style: bText(13, color: BColors.orangeText),
                  ),
                ),
              ],
              const SizedBox(height: BSpace.md),
              TextField(
                key: const Key('mode-device-name'),
                controller: _name,
                maxLength: 40,
                decoration: const InputDecoration(
                  labelText: 'Name this device (e.g. Counter tablet)',
                ),
              ),
              for (final m in StoreMode.values)
                Padding(
                  padding: const EdgeInsets.only(bottom: BSpace.sm),
                  child: BCard(
                    key: Key('mode-${m.wire}'),
                    onTap: _busy == null ? () => unawaited(_pick(m)) : null,
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        IconTile(
                          switch (m) {
                            StoreMode.pos => FA.cashRegister,
                            StoreMode.foh => FA.comments,
                            StoreMode.onePhone => FA.mobileScreen,
                          },
                          size: 44,
                          iconSize: 18,
                        ),
                        const SizedBox(width: BSpace.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                m.label,
                                style: bText(15, weight: FontWeight.w800),
                              ),
                              Text(
                                m.description,
                                style: bText(12, color: BColors.s500),
                              ),
                            ],
                          ),
                        ),
                        if (_busy == m)
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        else
                          const FaIcon(
                            FA.chevronRight,
                            size: 12,
                            color: BColors.s400,
                          ),
                      ],
                    ),
                  ),
                ),
              if (_error case final e?)
                Text(
                  e,
                  key: const Key('mode-error'),
                  style: bText(13, color: BColors.orangeText),
                ),
              if (widget.onLogOut case final out?)
                Align(
                  child: TextButton(
                    onPressed: out,
                    child: const Text('Log out'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Front of house (FOH): customers waiting on the store. Deposits to check
/// first, then active orders with a chat button. No menu or settings.
class FohOrdersView extends ConsumerWidget {
  const FohOrdersView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(myStoreProvider);
    return store.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: failureText(e, 'Could not load your store.'),
        onRetry: () async => ref.invalidate(myStoreProvider),
      ),
      data: (s) => s == null
          ? const EmptyView(
              icon: Icons.storefront_rounded,
              title: 'No store yet',
              message: 'Set up the store from the POS or one-phone mode.',
            )
          : _FohList(storeId: s.id),
    );
  }
}

class _FohList extends ConsumerWidget {
  const _FohList({required this.storeId});

  final String storeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(storeOrdersProvider(storeId));
    return orders.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: failureText(e, 'Could not load orders.'),
        onRetry: () async => ref.invalidate(storeOrdersProvider(storeId)),
      ),
      data: (list) {
        final active = list.where((o) => o.status.isActive).toList()
          ..sort((a, b) {
            int rank(Order o) => o.status == OrderStatus.awaitingDeposit
                ? 0
                : o.status == OrderStatus.placed
                ? 1
                : 2;
            return rank(a).compareTo(rank(b));
          });
        if (active.isEmpty) {
          return const EmptyView(
            icon: Icons.forum_rounded,
            title: 'No customers waiting',
            message: 'Active orders and deposits to check show here.',
          );
        }
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(storeOrdersProvider(storeId)),
          child: ListView.separated(
            padding: const EdgeInsets.all(BSpace.lg),
            itemCount: active.length,
            separatorBuilder: (_, _) => const SizedBox(height: BSpace.sm),
            itemBuilder: (context, i) {
              final o = active[i];
              final deposit = o.status == OrderStatus.awaitingDeposit;
              return BCard(
                key: Key('foh-${o.code}'),
                color: deposit ? BColors.cream : Colors.white,
                border: deposit ? BColors.orange : BColors.s100,
                padding: const EdgeInsets.all(14),
                onTap: () => unawaited(context.push(OrderPaths.order(o.id))),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            o.code,
                            style: bText(14, weight: FontWeight.w800),
                          ),
                          Text(
                            deposit
                                ? 'Check the deposit proof · '
                                      '${o.deposit.format()}'
                                : '${o.isPickup ? 'Pick-up · ' : ''}'
                                      '${o.statusText()} · cash '
                                      '${o.cashDue.format()}',
                            style: bText(
                              12,
                              color: deposit
                                  ? BColors.orangeText
                                  : BColors.s500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: Key('foh-chat-${o.code}'),
                      tooltip: 'Chat with the customer',
                      icon: const FaIcon(
                        FA.solidComments,
                        size: 16,
                        color: BColors.green,
                      ),
                      onPressed: () => openOrderChat(context, ref, o.id),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

/// One-phone mode: a bar on top of every page while new orders wait,
/// instead of a pop-up that stops other work. Tap it to open the orders.
class NewOrdersTopBar extends ConsumerWidget {
  const NewOrdersTopBar({required this.child, required this.onOpen, super.key});

  final Widget child;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(myStoreProvider).value;
    final orders = store == null
        ? const <Order>[]
        : ref.watch(storeOrdersProvider(store.id)).value ?? const <Order>[];
    final fresh = orders
        .where((o) => o.status == OrderStatus.placed && !o.customerChoosing)
        .length;
    return Column(
      children: [
        if (fresh > 0)
          Material(
            key: const Key('new-orders-bar'),
            color: BColors.orange,
            child: InkWell(
              onTap: onOpen,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      const FaIcon(
                        FA.solidBell,
                        size: 14,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          fresh == 1
                              ? '1 order waits for you. Tap to open.'
                              : '$fresh orders wait for you. Tap to open.',
                          style: bText(
                            14,
                            weight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const FaIcon(
                        FA.chevronRight,
                        size: 12,
                        color: Colors.white,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        Expanded(child: child),
      ],
    );
  }
}
