import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

/// An ad (uploaded WebP picture) or an infomercial (video link) on the
/// waiting page of a pending rider or merchant.
@immutable
class Promo {
  const Promo({
    required this.id,
    required this.kind,
    required this.title,
    this.body,
    this.photoUrl,
    this.videoUrl,
    this.linkUrl,
    this.local = false,
  });

  factory Promo.fromRow(Map<String, dynamic> r, String Function(String) url) =>
      Promo(
        id: r['id'] as String,
        kind: r['kind'] as String,
        title: r['title'] as String,
        body: r['body'] as String?,
        photoUrl: switch (r['photo_path']) {
          final String p => url(p),
          _ => null,
        },
        videoUrl: r['video_url'] as String?,
        linkUrl: r['link_url'] as String?,
        local: r['local'] as bool? ?? false,
      );

  final String id;

  /// `ad` or `infomercial`.
  final String kind;
  final String title;
  final String? body;
  final String? photoUrl;
  final String? videoUrl;
  final String? linkUrl;

  /// Made for the person's area (shown first).
  final bool local;

  bool get isVideo => kind == 'infomercial';

  /// Where a tap goes: the video for infomercials, else the ad's link.
  String? get opens => isVideo ? videoUrl : linkUrl;
}

/// One required document and the latest copy sent.
@immutable
class ApplicationDoc {
  const ApplicationDoc(this.type, this.status, this.note);

  final String type;

  /// null = not sent yet; else submitted, approved or rejected.
  final String? status;
  final String? note;
}

/// The pending application of a rider or merchant (`core.my_application`).
@immutable
class Application {
  const Application({
    required this.role,
    required this.status,
    required this.docs,
    this.storeName,
    this.storeStatus,
  });

  factory Application.fromJson(Map<String, dynamic> j) {
    final latest = {
      for (final d in (j['documents'] as List<dynamic>? ?? const []))
        (d as Map<String, dynamic>)['type'] as String: d,
    };
    final store = j['store'] as Map<String, dynamic>?;
    return Application(
      role: AppRole.fromWire(j['role']) ?? AppRole.deliveryRider,
      status: AccountStatus.fromWire(j['status']),
      docs: [
        for (final t in (j['required'] as List<dynamic>? ?? const []))
          ApplicationDoc(
            t as String,
            latest[t]?['status'] as String?,
            latest[t]?['note'] as String?,
          ),
      ],
      storeName: store?['name'] as String?,
      storeStatus: store?['status'] as String?,
    );
  }

  final AppRole role;
  final AccountStatus status;
  final List<ApplicationDoc> docs;
  final String? storeName;
  final String? storeStatus;

  int get sent => docs.where((d) => d.status != null).length;

  /// ID or selfie still missing: the other papers open after them.
  bool get identityFirst => docs.any(
    (d) =>
        (d.type == 'government_id' || d.type == 'selfie') &&
        (d.status == null || d.status == 'rejected'),
  );
  bool get anyRejected => docs.any((d) => d.status == 'rejected');
  bool get allSent => docs.isNotEmpty && sent == docs.length;
}

/// Reads the waiting page data. A class so tests can fake it.
class WaitingRepository {
  WaitingRepository(this._client);

  final SupabaseClient _client;

  Future<Application> application(AppRole role) async {
    try {
      final r = await _client
          .schema('core')
          .rpc<Map<String, dynamic>>(
            'my_application',
            params: {'p_role': role.wire},
          );
      return Application.fromJson(r);
    } on PostgrestException catch (_) {
      throw const UnexpectedFailure('Could not load your application.');
    } on Exception catch (_) {
      throw const NetworkFailure();
    }
  }

  Future<List<Promo>> promos(AppRole role) async {
    try {
      final rows = await _client
          .schema('core')
          .rpc<List<dynamic>>('waiting_promos', params: {'p_role': role.wire});
      final media = _client.storage.from('media');
      return [
        for (final r in rows)
          Promo.fromRow(r as Map<String, dynamic>, media.getPublicUrl),
      ];
    } on PostgrestException catch (_) {
      throw const UnexpectedFailure('Could not load news.');
    } on Exception catch (_) {
      throw const NetworkFailure();
    }
  }
}

final waitingRepositoryProvider = Provider<WaitingRepository>(
  (ref) => WaitingRepository(ref.watch(supabaseClientProvider)),
);

// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final applicationProvider = FutureProvider.autoDispose
    .family<Application, AppRole>(
      (ref, role) => ref.watch(waitingRepositoryProvider).application(role),
    );

/// Loads the application card again (document statuses and review notes).
void refreshApplication(WidgetRef ref, AppRole role) =>
    ref.invalidate(applicationProvider(role));

// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final _promosProvider = FutureProvider.autoDispose.family<List<Promo>, AppRole>(
  (ref, role) => ref.watch(waitingRepositoryProvider).promos(role),
);

/// Plain names of KYC document types (same names as `core.kyc_doc_type`).
String docLabel(String type) => switch (type) {
  'government_id' => 'Valid government ID',
  'selfie' => 'Live selfie',
  'drivers_license' => "Driver's license",
  'vehicle_or_cr' => 'Vehicle OR/CR',
  'nbi_clearance' => 'NBI clearance',
  'business_permit' => "Business or mayor's permit",
  'dti_or_sec' => 'DTI or SEC registration',
  'bir_2303' => 'BIR 2303',
  _ => type,
};

/// Waiting page body for a pending rider or merchant: where the
/// application stands, then local ads and infomercials.
class WaitingRoom extends ConsumerWidget {
  const WaitingRoom({required this.role, super.key});

  final AppRole role;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ApplicationCard(role: role),
        const SizedBox(height: BSpace.lg),
        _PromoFeed(role: role),
      ],
    );
  }
}

class _ApplicationCard extends ConsumerWidget {
  const _ApplicationCard({required this.role});

  final AppRole role;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(applicationProvider(role));
    return BCard(
      key: const Key('application-card'),
      child: app.when(
        skipError: false,
        loading: () => app.hasError
            ? _retry(ref, 'Could not load your application.')
            : const SizedBox(height: 64, child: LoadingView()),
        error: (_, _) => _retry(ref, 'Could not load your application.'),
        data: (a) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${a.role.label} application',
                    style: bText(15, weight: FontWeight.w700),
                  ),
                ),
                Tag(
                  a.anyRejected
                      ? 'Needs a new copy'
                      : a.allSent
                      ? 'Under review'
                      : 'Documents needed',
                  background: a.anyRejected ? BColors.cream : BColors.mint,
                  foreground: a.anyRejected
                      ? BColors.orangeText
                      : BColors.greenDark,
                ),
              ],
            ),
            const SizedBox(height: BSpace.xs),
            Text(
              '${a.sent} of ${a.docs.length} documents sent',
              style: bText(12, color: BColors.s600),
            ),
            if (a.identityFirst) ...[
              const SizedBox(height: BSpace.xs),
              Text(
                'Send your ID and live selfie first. The other papers open '
                'after that.',
                key: const Key('identity-first'),
                style: bText(12, color: BColors.s600),
              ),
            ],
            if (a.storeName != null) ...[
              const SizedBox(height: BSpace.xs),
              Text(
                'Store: ${a.storeName} (${(a.storeStatus ?? '').replaceAll('_', ' ')})',
                style: bText(12, color: BColors.s600),
              ),
            ],
            const SizedBox(height: BSpace.md),
            for (final d in a.docs) _DocLine(doc: d),
          ],
        ),
      ),
    );
  }

  Widget _retry(WidgetRef ref, String text) => Row(
    children: [
      Expanded(
        child: Text(text, style: bText(13, color: BColors.s600)),
      ),
      TextButton(
        onPressed: () => ref.invalidate(applicationProvider(role)),
        child: const Text('Try again'),
      ),
    ],
  );
}

class _DocLine extends StatelessWidget {
  const _DocLine({required this.doc});

  final ApplicationDoc doc;

  @override
  Widget build(BuildContext context) {
    final (icon, color, label) = switch (doc.status) {
      'approved' => (FA.circleCheck, BColors.ok, 'Approved'),
      'submitted' => (FA.clock, BColors.green, 'Checking'),
      'rejected' => (FA.circleExclamation, BColors.orangeText, 'Send again'),
      _ => (FA.circle, BColors.s400, 'Not sent'),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              FaIcon(icon, size: 13, color: color),
              const SizedBox(width: BSpace.sm),
              Expanded(child: Text(docLabel(doc.type), style: bText(13))),
              Text(
                label,
                style: bText(12, color: color, weight: FontWeight.w600),
              ),
            ],
          ),
          if (doc.status == 'rejected' && doc.note != null)
            Padding(
              padding: const EdgeInsets.only(left: 21, top: 2),
              child: Text(
                doc.note!,
                style: bText(11, color: BColors.orangeText),
              ),
            ),
        ],
      ),
    );
  }
}

class _PromoFeed extends ConsumerWidget {
  const _PromoFeed({required this.role});

  final AppRole role;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final promos = ref.watch(_promosProvider(role));
    return promos.when(
      skipError: false,
      // Ads are extra: while loading or on error, show nothing big.
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (list) => list.isEmpty
          ? const SizedBox.shrink()
          : Column(
              key: const Key('promo-feed'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'While you wait',
                  style: bText(15, weight: FontWeight.w700),
                ),
                const SizedBox(height: BSpace.sm),
                for (final p in list) ...[
                  _PromoCard(promo: p),
                  const SizedBox(height: BSpace.md),
                ],
              ],
            ),
    );
  }
}

class _PromoCard extends StatelessWidget {
  const _PromoCard({required this.promo});

  final Promo promo;

  Future<void> _open(BuildContext context) async {
    final uri = Uri.tryParse(promo.opens ?? '');
    if (uri == null || uri.scheme != 'https') return;
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Could not open the link.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final canOpen = promo.opens != null;
    return BCard(
      key: Key('promo-${promo.id}'),
      padding: EdgeInsets.zero,
      onTap: canOpen ? () => unawaited(_open(context)) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (promo.photoUrl != null)
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.network(
                      promo.photoUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          const ColoredBox(color: BColors.mint),
                    ),
                    if (promo.isVideo) const Center(child: _PlayBadge()),
                  ],
                ),
              ),
            )
          else if (promo.isVideo)
            const SizedBox(
              height: 120,
              child: ColoredBox(
                color: BColors.mint,
                child: Center(child: _PlayBadge()),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(BSpace.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        promo.title,
                        style: bText(14, weight: FontWeight.w700),
                      ),
                    ),
                    if (promo.local) const Tag('Near you', size: 10),
                  ],
                ),
                if (promo.body != null && promo.body!.isNotEmpty) ...[
                  const SizedBox(height: BSpace.xs),
                  Text(promo.body!, style: bText(12, color: BColors.s600)),
                ],
                if (canOpen) ...[
                  const SizedBox(height: BSpace.sm),
                  Text(
                    promo.isVideo ? 'Watch video' : 'Learn more',
                    style: bText(
                      12,
                      color: BColors.green,
                      weight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlayBadge extends StatelessWidget {
  const _PlayBadge();

  @override
  Widget build(BuildContext context) => Container(
    width: 52,
    height: 52,
    decoration: const BoxDecoration(
      color: Colors.white,
      shape: BoxShape.circle,
    ),
    child: const Center(
      child: FaIcon(FA.play, size: 18, color: BColors.green),
    ),
  );
}
