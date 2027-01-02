import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// How often a mobile number made and deleted an account
/// (`core.admin_number_history`). It outlives an erased account.
class NumberHistory {
  const NumberHistory({
    this.made = 0,
    this.deleted = 0,
    this.kept = 0,
    this.lines = const [],
  });

  factory NumberHistory.fromJson(Map<String, dynamic> j) {
    int n(String key) => (j[key] as num?)?.toInt() ?? 0;
    return NumberHistory(
      made: n('made'),
      deleted: n('deleted'),
      kept: n('kept'),
      lines: [
        for (final e in (j['events'] as List<dynamic>?) ?? const [])
          _line(e as Map<String, dynamic>),
      ],
    );
  }

  final int made;

  /// Times the whole account was deleted, [kept] of them taken back.
  final int deleted;
  final int kept;

  /// "Dec 29, 2026: account made", newest first.
  final List<String> lines;

  bool get isEmpty => lines.isEmpty;
  bool get repeated => made > 1 || deleted > 1;

  static String _line(Map<String, dynamic> e) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final d = DateTime.parse('${e['day']}');
    final day = '${months[d.month - 1]} ${d.day}, ${d.year}';
    final what = switch (e['scope']) {
      'delivery_rider' => 'rider role',
      'merchant' => 'store role',
      _ => 'account',
    };
    final happened = switch (e['kind']) {
      'made' => 'made',
      'deleted' => 'deleted by the person',
      'kept' => 'kept, deletion taken back',
      'erased' => 'erased after the 30 days',
      final other => '$other',
    };
    return '$day: $what $happened';
  }

  static String _times(int n) => n == 1 ? '1 time' : '$n times';

  String get summary => isEmpty
      ? 'No accounts on record for this number.'
      : 'Account made ${_times(made)}, deleted ${_times(deleted)}'
            '${kept == 0 ? '' : ' (kept again ${_times(kept)})'}.';
}

/// One person's number, by account id or by the number itself.
typedef NumberKey = ({String? userId, String? phone});

// ignore: specify_nonobvious_property_types, the riverpod type is not exported.
final numberHistoryProvider = FutureProvider.autoDispose
    .family<NumberHistory, NumberKey>(
      (ref, key) async => NumberHistory.fromJson(
        await ref
            .watch(supabaseClientProvider)
            .schema('core')
            .rpc<Map<String, dynamic>>(
              'admin_number_history',
              params: {'p_user': key.userId, 'p_phone': key.phone},
            ),
      ),
      retry: (_, _) => null,
    );

/// Staff only: how often this number was used, with the days on a tap. Orange
/// when it made or deleted an account more than once.
class NumberHistoryCard extends ConsumerWidget {
  const NumberHistoryCard({this.userId, this.phone, super.key});

  final String? userId;

  /// +639..., for a number that may have no account.
  final String? phone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final state = ref.watch(
      numberHistoryProvider((userId: userId, phone: phone)),
    );
    final h = state.value;
    final small = context.bText(12, color: c.s600, height: 1.5);
    if (h == null) {
      return Text(
        state.hasError
            ? 'Could not load how often this number was used.'
            : 'Checking how often this number was used…',
        style: small,
      );
    }
    return BCard(
      key: const Key('number-history'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      color: h.repeated ? c.cream : c.s50,
      border: c.s200,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: BSpace.sm),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          enabled: !h.isEmpty,
          title: Text(
            h.repeated ? 'This number was used before' : 'Use of this number',
            style: context.bText(
              13,
              weight: FontWeight.w800,
              color: h.repeated ? c.orangeText : c.s900,
            ),
          ),
          subtitle: Text(h.summary, style: small),
          children: [for (final l in h.lines) Text(l, style: small)],
        ),
      ),
    );
  }
}
