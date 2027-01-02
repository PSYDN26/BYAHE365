import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Call relay (Cloudflare TURN) use this month (B365-033).
@immutable
class RelayUsage {
  const RelayUsage({
    required this.configured,
    required this.relay,
    required this.month,
    required this.bytes,
    required this.freeBytes,
  });

  factory RelayUsage.fromJson(Map<String, dynamic> j) => RelayUsage(
    configured: j['configured'] == true,
    relay: j['relay'] == true,
    month: j['month'] as String? ?? '',
    bytes: (j['bytes'] as num?)?.toInt(),
    freeBytes: (j['free_bytes'] as num?)?.toInt() ?? 1000000000000,
  );

  /// False until the read-only Cloudflare analytics token is set.
  final bool configured;

  /// False while calls use free STUN only (no relay key yet).
  final bool relay;
  final String month;
  final int? bytes;
  final int freeBytes;

  double get share => bytes == null ? 0 : (bytes! / freeBytes).clamp(0, 1);

  /// Whole GB with a thousands comma, or one or two decimals when small.
  static String gb(int b) {
    final g = b / 1e9;
    if (g >= 10) {
      return g.round().toString().replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+(?!\d))'),
        (_) => ',',
      );
    }
    return g.toStringAsFixed(g >= 1 ? 1 : 2);
  }
}

abstract interface class RelayUsageSource {
  Future<RelayUsage> load();
}

class SupabaseRelayUsageSource implements RelayUsageSource {
  SupabaseRelayUsageSource(this._client);
  final SupabaseClient _client;

  @override
  Future<RelayUsage> load() async {
    try {
      final r = await _client.functions.invoke('turn-usage');
      return RelayUsage.fromJson(Map<String, dynamic>.from(r.data as Map));
    } on FunctionException catch (e) {
      if (e.status == 403) {
        throw const RejectedFailure(
          'Managers and up only.',
          code: 'not_allowed',
        );
      }
      throw const NetworkFailure();
    } on Exception catch (_) {
      throw const NetworkFailure();
    }
  }
}

final relayUsageSourceProvider = Provider<RelayUsageSource>(
  (ref) => SupabaseRelayUsageSource(Supabase.instance.client),
);

final relayUsageProvider = FutureProvider<RelayUsage>(
  (ref) => ref.watch(relayUsageSourceProvider).load(),
);

/// Dashboard card: "Call relay this month: X GB of 1,000 GB free".
/// Shown to managers and up; hidden for CSRs (the server refuses them).
class RelayUsageCard extends ConsumerWidget {
  const RelayUsageCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final u = ref.watch(relayUsageProvider);
    final err = u.error;
    if (err is RejectedFailure && err.code == 'not_allowed') {
      return const SizedBox.shrink();
    }
    final body = switch (u) {
      AsyncData(:final value) when !value.configured => Text(
        value.relay
            ? 'Usage is not set up yet. Calls use the relay.'
            : 'Not set up yet. Calls use free direct connections only.',
        key: const Key('relay-not-set'),
        style: context.bText(13, color: context.colors.s600),
      ),
      AsyncData(:final value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${RelayUsage.gb(value.bytes ?? 0)} GB of '
            '${RelayUsage.gb(value.freeBytes)} GB free',
            key: const Key('relay-used'),
            style: context.bText(18, weight: FontWeight.w900),
          ),
          const SizedBox(height: BSpace.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: value.share,
              minHeight: 8,
              backgroundColor: context.colors.s100,
              color: value.share >= 0.8
                  ? context.colors.danger
                  : context.colors.green,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${value.month}. Over the free amount costs US\$0.05 per GB.',
            style: context.bText(11, color: context.colors.s600),
          ),
        ],
      ),
      AsyncError() => Row(
        children: [
          Expanded(
            child: Text(
              'Could not load relay usage.',
              style: context.bText(13, color: context.colors.s600),
            ),
          ),
          TextButton(
            onPressed: () => ref.invalidate(relayUsageProvider),
            child: const Text('Retry'),
          ),
        ],
      ),
      _ => const LinearProgressIndicator(minHeight: 2),
    };
    return Padding(
      padding: const EdgeInsets.only(top: BSpace.lg),
      child: BCard(
        border: context.colors.s200,
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            IconTile(
              FA.phoneVolume,
              background: context.colors.mint,
              size: 40,
              iconSize: 16,
            ),
            const SizedBox(width: BSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Call relay this month',
                    style: context.bText(
                      12,
                      weight: FontWeight.w700,
                      color: context.colors.s500,
                    ),
                  ),
                  const SizedBox(height: 4),
                  body,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
