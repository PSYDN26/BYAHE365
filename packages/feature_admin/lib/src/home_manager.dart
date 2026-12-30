import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

final _bannersProvider = FutureProvider<List<HomeBanner>>(
  (ref) => ref.watch(homeRepositoryProvider).allBanners(),
);
final _featuredProvider = FutureProvider<List<String>>(
  (ref) => ref.watch(homeRepositoryProvider).featuredIds(),
);

/// Admin → Homepage manager (D20): hero banners and featured stores.
class HomeManager extends ConsumerWidget {
  const HomeManager({super.key});

  Future<void> _guard(BuildContext context, Future<void> Function() run) async {
    try {
      await run();
    } on AppFailure catch (e) {
      if (context.mounted) showFailure(context, e);
    }
  }

  Future<void> _addBanner(
    BuildContext context,
    WidgetRef ref,
    int count,
  ) async {
    final photo = await pickOrTell(
      context,
      () => pickWebp(PhotoUse.banner),
    );
    if (photo == null || !context.mounted) return;
    final title = TextEditingController();
    final sub = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New banner'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(
                  photo.bytes,
                  height: 140,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(height: BSpace.md),
              TextField(
                controller: title,
                maxLength: 80,
                decoration: const InputDecoration(labelText: 'Title'),
              ),
              const SizedBox(height: BSpace.sm),
              TextField(
                controller: sub,
                maxLength: 140,
                decoration: const InputDecoration(labelText: 'Subtitle'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    final t = title.text.trim();
    final s = sub.text.trim();
    title.dispose();
    sub.dispose();
    if (!(ok ?? false) || t.length < 2 || !context.mounted) return;
    await _guard(context, () async {
      await ref
          .read(homeRepositoryProvider)
          .addBanner(
            title: t,
            subtitle: s.isEmpty ? null : s,
            photo: photo.bytes,
            contentType: photo.mimeType,
            sort: count,
          );
      ref
        ..invalidate(_bannersProvider)
        ..invalidate(homeContentProvider);
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final banners = ref.watch(_bannersProvider);
    final featured = ref.watch(_featuredProvider);
    final food = ref.watch(liveStoresProvider(StoreKind.restaurant));
    final gifts = ref.watch(liveStoresProvider(StoreKind.pasalubong));
    final repo = ref.read(homeRepositoryProvider);
    final stores = [...?food.value, ...?gifts.value];
    final picked = featured.value ?? const <String>[];
    return ListView(
      padding: const EdgeInsets.all(BSpace.lg),
      children: [
        BCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const IconTile(FA.images, size: 38, iconSize: 15),
                  const SizedBox(width: BSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Hero banners',
                          style: context.bText(15, weight: FontWeight.w800),
                        ),
                        Text(
                          'Shown at the top of the customer home screen.',
                          style: context.bText(12, color: context.colors.s500),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: BSpace.md),
                  ActionButton(
                    label: 'Add banner',
                    expand: false,
                    icon: Icons.add_photo_alternate_rounded,
                    onPressed: () =>
                        _addBanner(context, ref, banners.value?.length ?? 0),
                  ),
                ],
              ),
              const SizedBox(height: BSpace.md),
              banners.when(
                loading: () =>
                    LinearProgressIndicator(color: context.colors.green),
                error: (e, _) => Text(
                  failureText(e, 'Could not load banners.'),
                  style: context.bText(13, color: context.colors.danger),
                ),
                data: (list) => Column(
                  children: [
                    if (list.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: BSpace.lg,
                        ),
                        child: Text(
                          'No banners yet. Tap Add banner to upload a hero photo.',
                          style: context.bText(13, color: context.colors.s500),
                        ),
                      ),
                    for (final b in list)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          border: Border(
                            top: BorderSide(color: context.colors.s100),
                          ),
                        ),
                        child: Row(
                          children: [
                            Opacity(
                              opacity: b.isActive ? 1 : 0.45,
                              child: Photo(b.photoUrl, size: 60),
                            ),
                            const SizedBox(width: BSpace.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          b.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: context.bText(
                                            14,
                                            weight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: BSpace.sm),
                                      Tag(
                                        b.isActive ? 'Active' : 'Hidden',
                                        background: b.isActive
                                            ? context.colors.okBg
                                            : context.colors.s100,
                                        foreground: b.isActive
                                            ? context.colors.okText
                                            : context.colors.s500,
                                        size: 10,
                                      ),
                                    ],
                                  ),
                                  if (b.subtitle != null &&
                                      b.subtitle!.trim().isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      b.subtitle!,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.bText(
                                        12,
                                        color: context.colors.s500,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: BSpace.sm),
                            Switch(
                              value: b.isActive,
                              onChanged: (v) => _guard(context, () async {
                                await repo.setBannerActive(b.id, active: v);
                                ref.invalidate(_bannersProvider);
                              }),
                            ),
                            IconButton(
                              tooltip: 'Delete',
                              icon: FaIcon(
                                FA.trashCan,
                                size: 15,
                                color: context.colors.danger,
                              ),
                              onPressed: () => _guard(context, () async {
                                await repo.deleteBanner(b.id);
                                ref.invalidate(_bannersProvider);
                              }),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: BSpace.lg),
        const FeaturedModeCard(),
        const SizedBox(height: BSpace.lg),
        BCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const IconTile(FA.star, size: 38, iconSize: 15),
                  const SizedBox(width: BSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Featured stores',
                          style: context.bText(15, weight: FontWeight.w800),
                        ),
                        Text(
                          'Manual mode: tick the stores to show on the customer home, in '
                          'this order. With none ticked, the app shows the best-rated stores.',
                          style: context.bText(
                            12,
                            color: context.colors.s500,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: BSpace.md),
              if (stores.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: BSpace.lg),
                  child: Center(
                    child: Text(
                      'No live stores yet.',
                      style: context.bText(13, color: context.colors.s500),
                    ),
                  ),
                )
              else
                for (final s in stores)
                  Padding(
                    padding: const EdgeInsets.only(bottom: BSpace.sm),
                    child: Builder(
                      builder: (context) {
                        final orderIndex = picked.indexOf(s.id);
                        final selected = orderIndex >= 0;
                        return ChoiceBox(
                          selected: selected,
                          title: s.name,
                          subtitle: s.kind == StoreKind.pasalubong
                              ? 'Pasalubong'
                              : 'Food',
                          trailing: selected
                              ? Tag('#${orderIndex + 1}', size: 10)
                              : null,
                          onTap: () => unawaited(
                            _guard(context, () async {
                              final next = [...picked];
                              selected ? next.remove(s.id) : next.add(s.id);
                              await repo.saveFeatured(next);
                              ref
                                ..invalidate(_featuredProvider)
                                ..invalidate(homeContentProvider);
                            }),
                          ),
                        );
                      },
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }
}

final homeSettingsProvider = FutureProvider<HomeSettings>(
  (ref) => ref.watch(homeRepositoryProvider).settings(),
);

/// Featured food mode (D21): Manual picks or Automatic score with weights.
class FeaturedModeCard extends ConsumerStatefulWidget {
  const FeaturedModeCard({super.key});

  @override
  ConsumerState<FeaturedModeCard> createState() => _FeaturedModeCardState();
}

class _FeaturedModeCardState extends ConsumerState<FeaturedModeCard> {
  HomeSettings? _draft;

  Widget _weight(String label, String help, int value, ValueChanged<int> on) =>
      Row(
        children: [
          SizedBox(
            width: 150,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: context.bText(13, weight: FontWeight.w700)),
                Text(
                  help,
                  style: context.bText(11, color: context.colors.s500),
                ),
              ],
            ),
          ),
          Expanded(
            child: Slider(
              key: Key('home-weight-$label'),
              value: value.toDouble(),
              max: 100,
              divisions: 20,
              label: '$value',
              onChanged: (v) => on(v.round()),
            ),
          ),
          SizedBox(
            width: 40,
            child: Text(
              '$value',
              style: context.bText(13, weight: FontWeight.w700),
            ),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final saved = ref.watch(homeSettingsProvider);
    return saved.when(
      loading: () => const SizedBox(height: 80, child: LoadingView()),
      error: (e, _) => ErrorView(
        message: failureText(e, 'Could not load featured settings.'),
        onRetry: () async => ref.invalidate(homeSettingsProvider),
      ),
      data: (server) {
        final d = _draft ?? server;
        void set(HomeSettings next) => setState(() => _draft = next);
        return BCard(
          key: const Key('featured-mode-card'),
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Featured food',
                style: context.bText(15, weight: FontWeight.w800),
              ),
              Text(
                'Manual: the stores you tick below. Automatic: each customer '
                'gets their own list (past orders, distance, reviews). Closed '
                'stores are skipped.',
                style: context.bText(
                  12,
                  color: context.colors.s500,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: BSpace.md),
              Wrap(
                spacing: BSpace.md,
                runSpacing: BSpace.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SegmentedButton<bool>(
                    key: const Key('featured-mode'),
                    segments: const [
                      ButtonSegment(value: false, label: Text('Manual')),
                      ButtonSegment(value: true, label: Text('Automatic')),
                    ],
                    selected: {d.automatic},
                    onSelectionChanged: (v) =>
                        set(d.copyWith(automatic: v.first)),
                  ),
                  DropdownButton<int>(
                    key: const Key('featured-count'),
                    value: d.count,
                    items: [
                      for (final n in const [3, 4, 5])
                        DropdownMenuItem(value: n, child: Text('Show $n')),
                    ],
                    onChanged: (n) => set(d.copyWith(count: n)),
                  ),
                ],
              ),
              if (d.automatic) ...[
                const SizedBox(height: BSpace.md),
                _weight(
                  'Past orders',
                  'Stores this customer ordered from',
                  d.wOrders,
                  (v) => set(d.copyWith(wOrders: v)),
                ),
                _weight(
                  'Recommendations',
                  'Not collected yet, so not counted',
                  d.wRecommend,
                  (v) => set(d.copyWith(wRecommend: v)),
                ),
                _weight(
                  'Distance',
                  'Closer stores rank higher',
                  d.wDistance,
                  (v) => set(d.copyWith(wDistance: v)),
                ),
                _weight(
                  'Reviews',
                  'Star rating, fair to new stores',
                  d.wReviews,
                  (v) => set(d.copyWith(wReviews: v)),
                ),
                if (!d.valid)
                  Text(
                    'Give at least one weight a value above 0.',
                    key: const Key('featured-weights-invalid'),
                    style: context.bText(12, color: context.colors.orangeText),
                  ),
              ],
              const SizedBox(height: BSpace.md),
              Align(
                alignment: Alignment.centerRight,
                child: ActionButton(
                  key: const Key('featured-save'),
                  label: 'Save',
                  expand: false,
                  onPressed: _draft == null || !d.valid
                      ? null
                      : () async {
                          try {
                            await ref
                                .read(homeRepositoryProvider)
                                .saveSettings(d);
                            setState(() => _draft = null);
                            ref
                              ..invalidate(homeSettingsProvider)
                              ..invalidate(homeContentProvider);
                          } on AppFailure catch (e) {
                            if (context.mounted) showFailure(context, e);
                          }
                        },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
