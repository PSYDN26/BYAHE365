import 'dart:async';

import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/support.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

abstract final class SupportPaths {
  static const list = '/support';
  static String ticket(String id) => '/support/$id';
  static String newForOrder(String orderId, {SupportTopic? topic}) =>
      '/orders/$orderId/help${topic == null ? '' : '?topic=${topic.wire}'}';
}

String _when(DateTime t) {
  final l = t.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${l.year}-${two(l.month)}-${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
}

// ------------------------------------------------------------ customer: new

/// Customer files a ticket about an order (B365-027, D29).
class NewTicketScreen extends ConsumerStatefulWidget {
  const NewTicketScreen({required this.orderId, this.topic, super.key});

  final String? orderId;
  final SupportTopic? topic;

  @override
  ConsumerState<NewTicketScreen> createState() => _NewTicketScreenState();
}

class _NewTicketScreenState extends ConsumerState<NewTicketScreen> {
  late SupportTopic? _topic = widget.topic;
  final _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final topic = _topic;
    final message = _text.text.trim();
    if (topic == null) {
      setState(() => _error = 'Pick what this is about.');
      return;
    }
    if (message.length < 5) {
      setState(() => _error = 'Tell us a bit more (at least 5 letters).');
      return;
    }
    setState(() => _error = null);
    try {
      final id = await ref
          .read(supportRepositoryProvider)
          .open(topic: topic, message: message, orderId: widget.orderId);
      ref.invalidate(supportTicketsProvider);
      if (mounted) context.pushReplacement(SupportPaths.ticket(id));
    } on Object catch (e) {
      if (mounted) {
        setState(() => _error = failureText(e, 'Could not send. Try again.'));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Get help')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'What is it about?',
          style: context.bText(14, weight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in SupportTopic.values)
              ChoiceChip(
                key: Key('help-topic-${t.wire}'),
                label: Text(t.text),
                selected: _topic == t,
                onSelected: (_) => setState(() => _topic = t),
              ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          key: const Key('help-message'),
          controller: _text,
          maxLines: 5,
          maxLength: 1000,
          decoration: const InputDecoration(
            labelText: 'What happened?',
            hintText:
                'For example: the store cancelled after I paid the '
                'deposit.',
          ),
        ),
        if (_error case final e?)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              e,
              key: const Key('help-error'),
              style: context.bText(13, color: context.colors.orangeText),
            ),
          ),
        Text(
          'Byahe365 support answers here and in your notifications.',
          style: context.bText(12, color: context.colors.s500),
        ),
        const SizedBox(height: 12),
        ActionButton(
          key: const Key('help-send'),
          label: 'Send to support',
          onPressed: _send,
        ),
      ],
    ),
  );
}

// ----------------------------------------------------------- customer: list

/// The customer's own tickets.
class MyTicketsScreen extends ConsumerWidget {
  const MyTicketsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Support')),
    body: const _MyTickets(),
  );
}

class _MyTickets extends StatefulWidget {
  const _MyTickets();

  @override
  State<_MyTickets> createState() => _MyTicketsState();
}

class _MyTicketsState extends State<_MyTickets> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      ChipRow(
        const ['Open', 'Resolved'],
        _tab,
        (i) => setState(() => _tab = i),
      ),
      Expanded(
        child: _TicketList(
          key: ValueKey(_tab),
          closed: _tab == 1,
          emptyTitle: _tab == 0 ? 'No open tickets' : 'No resolved tickets',
          emptyMessage: 'To ask for help, open an order and tap Get help.',
          onOpen: (t) => unawaited(context.push(SupportPaths.ticket(t.id))),
        ),
      ),
    ],
  );
}

/// Open, In progress or Resolved, the same words for customers and staff.
class TicketStatusTag extends StatelessWidget {
  const TicketStatusTag(this.status, {super.key});

  final SupportStatus status;

  @override
  Widget build(BuildContext context) => Tag(
    status.text,
    background: switch (status) {
      SupportStatus.open => context.colors.warmBg,
      SupportStatus.answered => context.colors.mint,
      SupportStatus.closed => context.colors.s100,
    },
    foreground: switch (status) {
      SupportStatus.open => context.colors.orangeText,
      SupportStatus.answered => context.colors.greenDark,
      SupportStatus.closed => context.colors.s600,
    },
  );
}

class _TicketList extends ConsumerWidget {
  const _TicketList({
    required this.closed,
    required this.emptyTitle,
    required this.emptyMessage,
    required this.onOpen,
    super.key,
  });

  final bool closed;
  final String emptyTitle;
  final String emptyMessage;
  final ValueChanged<SupportTicket> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(supportTicketsProvider(closed));
    return list.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: failureText(e, 'Could not load tickets.'),
        onRetry: () async => ref.invalidate(supportTicketsProvider(closed)),
      ),
      data: (tickets) => RefreshIndicator(
        onRefresh: () async => ref.invalidate(supportTicketsProvider(closed)),
        child: tickets.isEmpty
            ? ListView(
                children: [
                  EmptyView(
                    icon: Icons.support_agent_rounded,
                    title: emptyTitle,
                    message: emptyMessage,
                  ),
                ],
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final t in tickets)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: BCard(
                        key: Key('ticket-${t.id}'),
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  t.topic.text,
                                  style: context.bText(
                                    14,
                                    weight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              TicketStatusTag(t.status),
                            ],
                          ),
                          subtitle: Text('Updated ${_when(t.updatedAt)}'),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => onOpen(t),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

// ---------------------------------------------------------- ticket thread

/// One ticket: messages, reply box, and (staff) close.
class TicketScreen extends ConsumerWidget {
  const TicketScreen({required this.ticketId, super.key});

  final String ticketId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Support ticket')),
    body: TicketThread(ticketId: ticketId),
  );
}

class TicketThread extends ConsumerStatefulWidget {
  const TicketThread({required this.ticketId, this.staff = false, super.key});

  final String ticketId;

  /// Staff see a Close button and reply as Byahe365 support.
  final bool staff;

  @override
  ConsumerState<TicketThread> createState() => _TicketThreadState();
}

class _TicketThreadState extends ConsumerState<TicketThread> {
  final _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _refresh() {
    ref
      ..invalidate(supportTicketProvider(widget.ticketId))
      ..invalidate(supportMessagesProvider(widget.ticketId))
      ..invalidate(supportTicketsProvider);
  }

  Future<void> _reply() async {
    final body = _text.text.trim();
    if (body.isEmpty) {
      setState(() => _error = 'Write a message first.');
      return;
    }
    try {
      await ref.read(supportRepositoryProvider).reply(widget.ticketId, body);
      _text.clear();
      setState(() => _error = null);
      _refresh();
    } on Object catch (e) {
      setState(() => _error = failureText(e, 'Could not send. Try again.'));
    }
  }

  Future<void> _close() async {
    final note = _text.text.trim();
    try {
      await ref
          .read(supportRepositoryProvider)
          .close(widget.ticketId, note: note.isEmpty ? null : note);
      _text.clear();
      setState(() => _error = null);
      _refresh();
    } on Object catch (e) {
      setState(() => _error = failureText(e, 'Could not close. Try again.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ticket = ref.watch(supportTicketProvider(widget.ticketId));
    final messages = ref.watch(supportMessagesProvider(widget.ticketId));
    return ticket.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: failureText(e, 'Could not load the ticket.'),
        onRetry: () async => _refresh(),
      ),
      data: (t) {
        final closed = t.status == SupportStatus.closed;
        return Column(
          children: [
            ListTile(
              title: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    t.topic.text,
                    style: context.bText(15, weight: FontWeight.w800),
                  ),
                  TicketStatusTag(t.status, key: const Key('ticket-status')),
                ],
              ),
              subtitle: widget.staff ? null : Text(t.status.hint),
              trailing: t.orderId == null
                  ? null
                  : TextButton(
                      onPressed: () =>
                          unawaited(context.push('/orders/${t.orderId}')),
                      child: const Text('Open order'),
                    ),
            ),
            const Divider(height: 1),
            Expanded(
              child: messages.when(
                loading: () => const LoadingView(),
                error: (e, _) => ErrorView(
                  message: failureText(e, 'Could not load messages.'),
                  onRetry: () async => _refresh(),
                ),
                data: (list) => list.isEmpty
                    ? const EmptyView(
                        icon: Icons.forum_outlined,
                        title: 'No messages yet',
                      )
                    : ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          for (final m in list) _Bubble(m, staff: widget.staff),
                        ],
                      ),
              ),
            ),
            if (!closed)
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        key: const Key('ticket-reply'),
                        controller: _text,
                        maxLength: 1000,
                        minLines: 1,
                        maxLines: 4,
                        decoration: InputDecoration(
                          hintText: widget.staff
                              ? 'Answer as Byahe365 support (or a closing note)'
                              : 'Add a message',
                        ),
                      ),
                      if (_error case final e?)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            e,
                            key: const Key('ticket-error'),
                            style: context.bText(
                              13,
                              color: context.colors.orangeText,
                            ),
                          ),
                        ),
                      Row(
                        children: [
                          Expanded(
                            child: ActionButton(
                              key: const Key('ticket-send'),
                              label: 'Send',
                              onPressed: _reply,
                            ),
                          ),
                          if (widget.staff) ...[
                            const SizedBox(width: 8),
                            Expanded(
                              child: ActionButton(
                                key: const Key('ticket-close'),
                                label: 'Close ticket',
                                variant: ActionButtonVariant.outline,
                                onPressed: _close,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'This ticket is closed. Open a new one from the order if '
                  'you still need help.',
                  style: context.bText(13, color: context.colors.s500),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.m, {required this.staff});

  final SupportMessage m;
  final bool staff;

  @override
  Widget build(BuildContext context) {
    final mine = m.fromStaff == staff;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        constraints: const BoxConstraints(maxWidth: 420),
        decoration: BoxDecoration(
          color: m.fromStaff ? context.colors.mint : context.colors.s100,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              m.fromStaff ? 'Byahe365 support' : 'Customer',
              style: context.bText(
                11,
                weight: FontWeight.w800,
                color: context.colors.s500,
              ),
            ),
            const SizedBox(height: 4),
            Text(m.body, style: context.bText(14)),
            const SizedBox(height: 4),
            Text(
              _when(m.at),
              style: context.bText(10, color: context.colors.s500),
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- staff queue

/// CSR queue on the Partners web: open/answered first, then closed.
class SupportQueue extends ConsumerStatefulWidget {
  const SupportQueue({super.key});

  @override
  ConsumerState<SupportQueue> createState() => _SupportQueueState();
}

class _SupportQueueState extends ConsumerState<SupportQueue> {
  int _tab = 0;
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    final list = Column(
      children: [
        ChipRow(
          const ['Open', 'Resolved'],
          _tab,
          (i) => setState(() {
            _tab = i;
            _selected = null;
          }),
        ),
        Expanded(
          child: _TicketList(
            closed: _tab == 1,
            emptyTitle: _tab == 0 ? 'No open tickets' : 'No resolved tickets',
            emptyMessage: 'Customer tickets show here.',
            onOpen: (t) => setState(() => _selected = t.id),
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth < 800) {
          return selected == null
              ? list
              : Column(
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => setState(() => _selected = null),
                        icon: const Icon(Icons.arrow_back_rounded),
                        label: const Text('All tickets'),
                      ),
                    ),
                    Expanded(
                      child: TicketThread(
                        key: ValueKey(selected),
                        ticketId: selected,
                        staff: true,
                      ),
                    ),
                  ],
                );
        }
        return Row(
          children: [
            SizedBox(width: 360, child: list),
            const VerticalDivider(width: 1),
            Expanded(
              child: selected == null
                  ? const EmptyView(
                      icon: Icons.support_agent_rounded,
                      title: 'Pick a ticket',
                    )
                  : TicketThread(
                      key: ValueKey(selected),
                      ticketId: selected,
                      staff: true,
                    ),
            ),
          ],
        );
      },
    );
  }
}
