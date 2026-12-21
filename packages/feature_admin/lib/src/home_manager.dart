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
    final photo = await pickWebp(PhotoUse.banner);
    if (photo == null || !context.mounted) return;
    final title = TextEditingController();
    final sub = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New banner'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(photo.bytes, height: 120, fit: BoxFit.cover),
            ),
            TextField(
              controller: title,
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'Title'),
            ),
            TextField(
              controller: sub,
              maxLength: 140,
              decoration: const InputDecoration(labelText: 'Subtitle'),
            ),
          ],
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
        Row(
          children: [
            const Expanded(
              child: Text(
                'Hero banners',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
              ),
            ),
            FilledButton.icon(
              onPressed: () => unawaited(
                _addBanner(context, ref, banners.value?.length ?? 0),
              ),
              icon: const Icon(Icons.add_photo_alternate_rounded),
              label: const Text('Add banner'),
            ),
          ],
        ),
        banners.when(
          loading: () => const LinearProgressIndicator(),
          error: (e, _) => Text(failureText(e, 'Could not load banners.')),
          data: (list) => Column(
            children: [
              if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(BSpace.lg),
                  child: Text('No banners yet.'),
                ),
              for (final b in list)
                ListTile(
                  leading: Photo(b.photoUrl, size: 56),
                  title: Text(b.title),
                  subtitle: Text(b.subtitle ?? ''),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Switch(
                        value: b.isActive,
                        onChanged: (v) => _guard(context, () async {
                          await repo.setBannerActive(b.id, active: v);
                          ref.invalidate(_bannersProvider);
                        }),
                      ),
                      IconButton(
                        tooltip: 'Delete',
                        icon: const Icon(Icons.delete_outline_rounded),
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
        const Divider(height: BSpace.xxl),
        const Text(
          'Featured stores',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        const Text(
          'Tick the stores to show on the customer home, in this order. '
          'With none ticked, the app shows the best-rated stores.',
          style: TextStyle(color: BColors.muted),
        ),
        for (final s in stores)
          CheckboxListTile(
            value: picked.contains(s.id),
            title: Text(s.name),
            subtitle: Text(
              s.kind == StoreKind.pasalubong ? 'Pasalubong' : 'Food',
            ),
            onChanged: (v) => _guard(context, () async {
              final next = [...picked];
              (v ?? false) ? next.add(s.id) : next.remove(s.id);
              await repo.saveFeatured(next);
              ref
                ..invalidate(_featuredProvider)
                ..invalidate(homeContentProvider);
            }),
          ),
      ],
    );
  }
}
