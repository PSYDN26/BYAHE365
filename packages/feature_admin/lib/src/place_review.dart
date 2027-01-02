import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_maps/byahe_maps.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_admin/src/admin_data.dart';
import 'package:feature_admin/src/admin_screens.dart' show askText;
import 'package:feature_orders/feature_orders.dart'
    show failureText, showFailure;
import 'package:feature_profile/feature_profile.dart'
    show placeCategories, placeReportReasons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

// ignore: specify_nonobvious_property_types, Riverpod 3 has no public family type name.
final placeSuggestionsProvider = FutureProvider.autoDispose
    .family<List<PlaceSuggestionRow>, String>(
      (ref, status) =>
          ref.watch(adminRepositoryProvider).placeSuggestions(status),
    );

// ignore: specify_nonobvious_property_types, Riverpod 3 has no public provider type name here.
final placeReportsProvider = FutureProvider.autoDispose<List<PlaceReportRow>>(
  (ref) => ref.watch(adminRepositoryProvider).placeReports(),
);

/// Opens a link in a new tab. Injectable for tests.
typedef LinkOpener = Future<void> Function(Uri url);

Future<void> _openLink(Uri url) async {
  await launchUrl(url, webOnlyWindowName: '_blank');
}

/// Staff: community place suggestions and reports (ENH-004). CSR and up.
class PlaceReview extends ConsumerStatefulWidget {
  const PlaceReview({this.openLink = _openLink, super.key});

  final LinkOpener openLink;

  @override
  ConsumerState<PlaceReview> createState() => _PlaceReviewState();
}

class _PlaceReviewState extends ConsumerState<PlaceReview> {
  String _tab = 'pending';

  Future<void> _act(
    PlaceSuggestionRow s,
    String action, {
    String? mergeInto,
  }) async {
    String? note;
    if (action == 'reject') {
      note = await askText(context, 'Reason for rejecting');
      if (note == null || note.trim().length < 3) return;
    }
    try {
      await ref
          .read(adminRepositoryProvider)
          .reviewPlaceSuggestion(
            s.id,
            action,
            note: note,
            mergeInto: mergeInto,
          );
      ref.invalidate(placeSuggestionsProvider);
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    }
  }

  Future<void> _resolve(PlaceReportRow r, String action) async {
    try {
      await ref
          .read(adminRepositoryProvider)
          .resolvePlaceReports(r.source, r.placeId, action);
      ref.invalidate(placeReportsProvider);
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    }
  }

  Future<void> _photo(String path) async {
    try {
      final url = await ref.read(adminRepositoryProvider).placePhotoUrl(path);
      await widget.openLink(Uri.parse(url));
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(BSpace.lg),
    children: [
      BCard(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Place suggestions',
              style: context.bText(15, weight: FontWeight.w800),
            ),
            Text(
              'Places people want added to search. Nothing shows to anyone '
              'until you approve it. The checks are free hints, not proof: '
              'open Google Maps and look before you approve.',
              style: context.bText(12, color: context.colors.s500),
            ),
            const SizedBox(height: BSpace.md),
            SegmentedButton<String>(
              key: const Key('place-tabs'),
              segments: const [
                ButtonSegment(value: 'pending', label: Text('Waiting')),
                ButtonSegment(value: 'approved', label: Text('Approved')),
                ButtonSegment(value: 'rejected', label: Text('Rejected')),
                ButtonSegment(value: 'merged', label: Text('Merged')),
                ButtonSegment(value: 'reports', label: Text('Reports')),
              ],
              selected: {_tab},
              onSelectionChanged: (v) => setState(() => _tab = v.first),
            ),
          ],
        ),
      ),
      const SizedBox(height: BSpace.md),
      if (_tab == 'reports') ..._reports() else ..._suggestions(),
    ],
  );

  List<Widget> _suggestions() {
    final list = ref.watch(placeSuggestionsProvider(_tab));
    return list.when(
      skipError: false,
      loading: () => [
        if (list.hasError)
          ErrorView(
            message: failureText(list.error!, 'Could not load suggestions.'),
            onRetry: () async => ref.invalidate(placeSuggestionsProvider),
          )
        else
          const SizedBox(height: 200, child: LoadingView()),
      ],
      error: (e, _) => [
        ErrorView(
          message: failureText(e, 'Could not load suggestions.'),
          onRetry: () async => ref.invalidate(placeSuggestionsProvider),
        ),
      ],
      data: (rows) => rows.isEmpty
          ? const [
              EmptyView(
                icon: Icons.add_location_alt_outlined,
                title: 'Nothing here',
              ),
            ]
          : [
              for (final s in rows)
                _SuggestionCard(
                  s: s,
                  onMaps: () => widget.openLink(s.googleMapsUrl),
                  onPhoto: s.photoPath == null
                      ? null
                      : () => _photo(s.photoPath!),
                  onApprove: () => _act(s, 'approve'),
                  onReject: () => _act(s, 'reject'),
                  onMerge: (target) => _act(s, 'merge', mergeInto: target),
                ),
            ],
    );
  }

  List<Widget> _reports() {
    final list = ref.watch(placeReportsProvider);
    return list.when(
      skipError: false,
      loading: () => [
        if (list.hasError)
          ErrorView(
            message: failureText(list.error!, 'Could not load reports.'),
            onRetry: () async => ref.invalidate(placeReportsProvider),
          )
        else
          const SizedBox(height: 200, child: LoadingView()),
      ],
      error: (e, _) => [
        ErrorView(
          message: failureText(e, 'Could not load reports.'),
          onRetry: () async => ref.invalidate(placeReportsProvider),
        ),
      ],
      data: (rows) => rows.isEmpty
          ? const [
              EmptyView(icon: Icons.flag_outlined, title: 'No open reports'),
            ]
          : [
              for (final r in rows)
                Padding(
                  key: Key('place-report-row-${r.placeId}'),
                  padding: const EdgeInsets.only(bottom: BSpace.md),
                  child: BCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          r.name,
                          style: context.bText(14, weight: FontWeight.w800),
                        ),
                        Text(
                          '${r.reports} report${r.reports == 1 ? '' : 's'} · '
                          '${r.reasons.map((x) => placeReportReasons[x] ?? x).join(', ')}'
                          ' · ${r.source == 'osm' ? 'OpenStreetMap' : 'Community'}'
                          '${r.hidden
                              ? ' · Hidden'
                              : r.reports >= 3
                              ? ' · Hidden from search until checked'
                              : ''}',
                          style: context.bText(12, color: context.colors.s500),
                        ),
                        const SizedBox(height: BSpace.sm),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (r.lat != null)
                              OutlinedButton.icon(
                                onPressed: () => widget.openLink(
                                  Uri.https('www.google.com', '/maps/search/', {
                                    'api': '1',
                                    'query': '${r.lat},${r.lng}',
                                  }),
                                ),
                                icon: const Icon(Icons.map_outlined, size: 16),
                                label: const Text('Open in Google Maps'),
                              ),
                            OutlinedButton(
                              key: Key('report-keep-${r.placeId}'),
                              onPressed: () => _resolve(r, 'keep'),
                              child: const Text('Place is fine'),
                            ),
                            OutlinedButton(
                              key: Key('report-hide-${r.placeId}'),
                              onPressed: () => _resolve(r, 'hide'),
                              child: const Text('Hide from search'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            ],
    );
  }
}

class _SuggestionCard extends StatelessWidget {
  const _SuggestionCard({
    required this.s,
    required this.onMaps,
    required this.onApprove,
    required this.onReject,
    required this.onMerge,
    this.onPhoto,
  });

  final PlaceSuggestionRow s;
  final VoidCallback onMaps;
  final VoidCallback? onPhoto;
  final Future<void> Function() onApprove;
  final Future<void> Function() onReject;
  final Future<void> Function(String target) onMerge;

  @override
  Widget build(BuildContext context) {
    String near(Map<String, dynamic>? m) =>
        m == null ? '' : '${m['name']} (${m['distance_m']} m)';
    final checks = <(bool, String)>[
      (
        s.overture != null,
        s.overture != null
            ? 'Overture Places has ${near(s.overture)}'
            : 'No similar place in Overture Places within 150 m',
      ),
      (
        s.osm != null,
        s.osm != null
            ? 'OpenStreetMap has ${near(s.osm)}. It may already be listed'
            : 'No similar place in OpenStreetMap within 150 m',
      ),
      (
        s.gpsDistanceM != null && s.gpsDistanceM! <= 200,
        s.gpsDistanceM == null
            ? "Sender's phone location was not available"
            : "Sender's phone was ${s.gpsDistanceM} m from the pin",
      ),
      (s.photoPath != null, s.photoPath != null ? 'Has a photo' : 'No photo'),
      (
        s.otherPeople > 0,
        s.otherPeople > 0
            ? '${s.otherPeople} other person(s) suggested the same place'
            : 'No one else suggested it yet',
      ),
    ];
    final pending = s.status == 'pending';
    return Padding(
      key: Key('place-suggestion-${s.id}'),
      padding: const EdgeInsets.only(bottom: BSpace.md),
      child: BCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.name,
                        style: context.bText(15, weight: FontWeight.w800),
                      ),
                      Text(
                        [
                          placeCategories[s.category] ?? s.category,
                          if (s.barangay case final b?) 'near ${b['name']}',
                          ?s.landmark,
                        ].join(' · '),
                        style: context.bText(12, color: context.colors.s500),
                      ),
                    ],
                  ),
                ),
                Container(
                  key: Key('place-score-${s.id}'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color:
                        (s.score >= 50
                                ? context.colors.green
                                : context.colors.orangeText)
                            .withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Score ${s.score}/100',
                    style: context.bText(
                      12,
                      weight: FontWeight.w800,
                      color: s.score >= 50
                          ? context.colors.green
                          : context.colors.orangeText,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: BSpace.sm),
            PinPreview(point: LatLng(s.lat, s.lng), height: 160),
            const SizedBox(height: BSpace.sm),
            for (final (ok, text) in checks)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Row(
                  children: [
                    Icon(
                      ok
                          ? Icons.check_circle_rounded
                          : Icons.remove_circle_outline,
                      size: 16,
                      color: ok ? context.colors.green : context.colors.s400,
                    ),
                    const SizedBox(width: 6),
                    Expanded(child: Text(text, style: context.bText(12))),
                  ],
                ),
              ),
            if (s.duplicate case final d?)
              Text(
                'Possible duplicate of approved place ${near(d)}',
                key: Key('place-duplicate-${s.id}'),
                style: context.bText(
                  12,
                  color: context.colors.orangeText,
                  weight: FontWeight.w700,
                ),
              ),
            if (s.reviewNote case final n?)
              Text(
                'Note: $n',
                style: context.bText(12, color: context.colors.s500),
              ),
            const SizedBox(height: BSpace.sm),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  key: Key('place-maps-${s.id}'),
                  onPressed: onMaps,
                  icon: const Icon(Icons.map_outlined, size: 16),
                  label: const Text('Open in Google Maps'),
                ),
                if (onPhoto != null)
                  OutlinedButton.icon(
                    onPressed: onPhoto,
                    icon: const Icon(Icons.photo_outlined, size: 16),
                    label: const Text('View photo'),
                  ),
                if (pending && s.own)
                  Text(
                    'Your own suggestion: another staff member must review it.',
                    style: context.bText(12, color: context.colors.s500),
                  ),
                if (pending && !s.own) ...[
                  if (s.duplicate case final d?)
                    OutlinedButton(
                      key: Key('place-merge-${s.id}'),
                      onPressed: () =>
                          unawaited(onMerge('community:${d['id']}')),
                      child: const Text('Same as approved place'),
                    )
                  else if (s.osm case final o?)
                    OutlinedButton(
                      key: Key('place-merge-${s.id}'),
                      onPressed: () => unawaited(onMerge('osm:${o['id']}')),
                      child: const Text('Already on the map'),
                    ),
                  OutlinedButton(
                    key: Key('place-reject-${s.id}'),
                    onPressed: () => unawaited(onReject()),
                    child: const Text('Reject'),
                  ),
                  ActionButton(
                    key: Key('place-approve-${s.id}'),
                    label: 'Approve',
                    expand: false,
                    onPressed: onApprove,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
