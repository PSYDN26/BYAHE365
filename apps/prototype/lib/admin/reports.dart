part of 'admin.dart';

/// Admin → Reports: suspicious-activity reports and complaints sent from the
/// customer or rider chat. Each one carries a frozen copy of the conversation.
class AdminReportsPage extends StatefulWidget {
  const AdminReportsPage({super.key});
  @override
  State<AdminReportsPage> createState() => _AdminReportsPageState();
}

class _AdminReportsPageState extends State<AdminReportsPage> {
  int f = 0;

  @override
  Widget build(BuildContext context) => AdminShell(
    active: 'Reports & tickets',
    title: 'Reports & tickets',
    child: ListenableBuilder(
      listenable: chatHub,
      builder: (context, _) {
        final all = chatHub.reports;
        final open = all.where((r) => r.status == ReportStatus.open).toList();
        final list = switch (f) {
          1 => open,
          2 => all.where((r) => r.isTicket).toList(),
          3 => all.where((r) => r.status != ReportStatus.open).toList(),
          _ => all,
        };
        return _page(
          [
            _wrapRow([
                _miniStat(FA.solidFlag, const Color(0xFFDC2626), '${open.where((r) => !r.isTicket).length}', 'Open reports'),
                _miniStat(FA.ticket, BColors.orangeText, '${open.where((r) => r.isTicket).length}', 'Open refund tickets'),
                _miniStat(FA.userShield, BColors.blue, '${all.where((r) => r.by == ChatSide.customer).length}', 'From customers'),
                _miniStat(FA.motorcycle, BColors.orange, '${all.where((r) => r.by == ChatSide.rider).length}', 'From riders'),
                _miniStat(FA.solidCircleCheck, const Color(0xFF16A34A), '${all.length - open.length}', 'Closed'),
            ]),
            const SizedBox(height: 18),
            ChipRow(const ['All', 'Open', 'Refund tickets', 'Closed'], f, (i) => setState(() => f = i), padding: EdgeInsets.zero),
            const SizedBox(height: 14),
            if (list.isEmpty)
              Box(child: Text('No reports here.', style: ts(13, color: BColors.s500)))
            else
              for (final r in list) _row(context, r),
          ],
          title: 'Chat reports and CSR tickets',
          sub: 'Reports: suspicious activity and complaints from the order chat. Tickets: a shop cancelled after the customer paid a deposit; CSR resolves the refund. The conversation is attached as it was when sent.',
        );
      },
    ),
  );

  Widget _row(BuildContext context, ChatReport r) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Box(
      radius: 14,
      border: BColors.s200,
      shadow: const [],
      onTap: () => _open(context, r),
      child: Row(
        children: [
          IconTile(
            r.isTicket ? FA.ticket : FA.solidFlag,
            color: r.status != ReportStatus.open ? BColors.s400 : (r.isTicket ? BColors.orangeText : const Color(0xFFDC2626)),
            size: 36,
            iconSize: 14,
            radius: 10,
          ),
          const SizedBox(width: 12),
          Expanded(flex: 3, child: _two(r.isTicket ? 'Refund ${peso(r.amount ?? 0)}' : r.reason.label, '${r.id} · order #${r.orderCode}')),
          Expanded(flex: 3, child: _two('${r.byName} → ${r.aboutName}', _who(r))),
          Expanded(flex: 2, child: _two(_ago(r.at), '${r.transcript.where((m) => m.side != ChatSide.system).length} messages')),
          _statusChip(r.status),
        ],
      ),
    ),
  );

  String _who(ChatReport r) {
    if (r.isTicket) return 'Deposit refund ticket';
    String n(ChatSide s) => switch (s) {
      ChatSide.customer => 'Customer',
      ChatSide.rider => 'Rider',
      ChatSide.merchant => 'Merchant',
      ChatSide.system => 'System',
    };
    return '${n(r.by)} report';
  }

  String _ago(DateTime t) {
    final m = DateTime.now().difference(t).inMinutes;
    if (m < 1) return 'Just now';
    if (m < 60) return '$m min ago';
    if (m < 60 * 24) return '${m ~/ 60} h ago';
    return '${m ~/ (60 * 24)} d ago';
  }

  Widget _statusChip(ReportStatus s) => switch (s) {
    ReportStatus.open => const Chip2('OPEN', bg: Color(0xFFFEE2E2), fg: Color(0xFF991B1B), size: 10, radius: 6),
    ReportStatus.reviewed => const Chip2('DONE', bg: Color(0xFFDCFCE7), fg: Color(0xFF166534), size: 10, radius: 6),
    ReportStatus.dismissed => const Chip2('DISMISSED', bg: BColors.s100, fg: BColors.s600, size: 10, radius: 6),
  };

  void _open(BuildContext context, ChatReport r) => showDialog<void>(
    context: context,
    builder: (c) => Dialog(
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (r.isTicket) ...[
                    const Chip2('TICKET', bg: Color(0xFFFFF7ED), fg: BColors.orangeText, size: 10, radius: 6),
                    const SizedBox(width: 8),
                  ],
                  Expanded(child: Text(r.isTicket ? 'Deposit refund · ${peso(r.amount ?? 0)}' : r.reason.label, style: ts(18, w: w8))),
                  _statusChip(r.status),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                r.isTicket
                    ? '${r.id} · order #${r.orderCode} · ${r.aboutName} cancelled after ${r.byName} paid a confirmed deposit. Contact the shop, then refund the customer.'
                    : '${r.id} · order #${r.orderCode} · ${r.byName} reported ${r.aboutName}',
                style: ts(12, color: BColors.s500, h: 1.4),
              ),
              if (r.details.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: const Color(0xFFFEF3F2), borderRadius: BorderRadius.circular(10)),
                  child: Text('“${r.details}”', style: ts(13, color: const Color(0xFF7A271A), h: 1.45)),
                ),
              ],
              const SizedBox(height: 14),
              Text('Conversation (as reported)', style: ts(12, w: w8, color: BColors.s500)),
              const SizedBox(height: 8),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(color: BColors.s50, borderRadius: BorderRadius.circular(12), border: Border.all(color: BColors.s200)),
                  child: ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      for (final m in r.transcript)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 92,
                                child: Text(
                                  switch (m.side) {
                                    ChatSide.customer => 'Customer',
                                    ChatSide.rider => 'Rider',
                                    ChatSide.merchant => 'Merchant',
                                    ChatSide.system => 'System',
                                  },
                                  style: ts(11, w: w8, color: m.side == r.by ? BColors.blue : (m.side == ChatSide.system ? BColors.s400 : BColors.orangeText)),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  m.callSecs == null ? m.text : 'Call: ${m.text}${m.callSecs! > 0 ? ' (${m.callSecs! ~/ 60}:${(m.callSecs! % 60).toString().padLeft(2, '0')})' : ''}',
                                  style: ts(12, color: m.side == ChatSide.system ? BColors.s500 : BColors.s900),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: () => Navigator.of(c).pop(), child: Text('Close', style: ts(13, w: w7, color: BColors.s600))),
                  if (r.status == ReportStatus.open) ...[
                    const SizedBox(width: 8),
                    _btn(r.isTicket ? 'Close' : 'Dismiss', () {
                      chatHub.setStatus(r, ReportStatus.dismissed);
                      Navigator.of(c).pop();
                    }, dark: false),
                    const SizedBox(width: 8),
                    _btn(r.isTicket ? 'Refund resolved' : 'Action taken', () {
                      chatHub.setStatus(r, ReportStatus.reviewed);
                      Navigator.of(c).pop();
                    }),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
