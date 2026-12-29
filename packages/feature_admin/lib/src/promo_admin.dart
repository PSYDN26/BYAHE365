import 'dart:async';
import 'dart:typed_data';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/feature_orders.dart'
    show failureText, showFailure;
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Same rule as `core.promo_video_ok` (the server checks again).
final RegExp promoVideoPattern = RegExp(
  r'^https://(www\.|m\.)?(youtube\.com/(watch\?v=|shorts/|embed/|live/)|youtu\.be/|facebook\.com/|fb\.watch/|vimeo\.com/|tiktok\.com/)[A-Za-z0-9_./?=&%@:+-]{2,}$',
);

/// One row of `core.promos` for the admin list.
class PromoRow {
  const PromoRow({
    required this.id,
    required this.kind,
    required this.title,
    required this.audience,
    required this.isActive,
    required this.sort,
    this.body,
    this.photoPath,
    this.photoUrl,
    this.videoUrl,
    this.linkUrl,
    this.areaId,
  });

  factory PromoRow.fromRow(
    Map<String, dynamic> r,
    String Function(String) url,
  ) => PromoRow(
    id: r['id'] as String,
    kind: r['kind'] as String,
    title: r['title'] as String,
    body: r['body'] as String?,
    photoPath: r['photo_path'] as String?,
    photoUrl: switch (r['photo_path']) {
      final String p => url(p),
      _ => null,
    },
    videoUrl: r['video_url'] as String?,
    linkUrl: r['link_url'] as String?,
    audience: {
      for (final a in (r['audience'] as List<dynamic>? ?? const []))
        ?AppRole.fromWire(a),
    },
    areaId: (r['area_id'] as num?)?.toInt(),
    isActive: r['is_active'] as bool? ?? true,
    sort: (r['sort'] as num?)?.toInt() ?? 0,
  );

  final String id;
  final String kind;
  final String title;
  final String? body;
  final String? photoPath;
  final String? photoUrl;
  final String? videoUrl;
  final String? linkUrl;
  final Set<AppRole> audience;
  final int? areaId;
  final bool isActive;
  final int sort;

  bool get isVideo => kind == 'infomercial';
}

/// What the editor sends. A new [photo] replaces the old picture.
class PromoDraft {
  const PromoDraft({
    required this.kind,
    required this.title,
    required this.audience,
    this.body,
    this.videoUrl,
    this.linkUrl,
    this.areaId,
    this.photo,
    this.photoType,
  });

  final String kind;
  final String title;
  final String? body;
  final String? videoUrl;
  final String? linkUrl;
  final Set<AppRole> audience;
  final int? areaId;
  final Uint8List? photo;
  final String? photoType;
}

/// Staff level 2+ (RLS and the storage policy check again).
class PromoAdminRepository {
  PromoAdminRepository(this._client);

  final SupabaseClient _client;

  SupabaseQueryBuilder get _table => _client.schema('core').from('promos');

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw e.code == '42501'
          ? const RejectedFailure('Only managers can change ads.')
          : const UnexpectedFailure('Could not save. Check the fields.');
    } on StorageException catch (_) {
      throw const UnexpectedFailure('Picture upload failed. Try again.');
    } on AppFailure {
      rethrow;
    } on Exception catch (_) {
      throw const NetworkFailure();
    }
  }

  Future<List<PromoRow>> list() => _guard(() async {
    final rows = await _table
        .select()
        .order('sort', ascending: true)
        .order('created_at', ascending: false)
        .limit(200);
    final media = _client.storage.from('media');
    return [for (final r in rows) PromoRow.fromRow(r, media.getPublicUrl)];
  });

  /// Service areas for the "Where" choice (id, name).
  Future<List<(int, String)>> areas() => _guard(() async {
    final rows = await _client
        .schema('core')
        .rpc<List<dynamic>>('admin_service_areas');
    return [
      for (final r in rows.cast<Map<String, dynamic>>())
        ((r['id'] as num).toInt(), r['name'] as String),
    ];
  });

  Future<void> save(PromoDraft d, {PromoRow? old}) => _guard(() async {
    var path = old?.photoPath;
    final photo = d.photo;
    if (photo != null) {
      final ext = d.photoType == 'image/webp' ? 'webp' : 'jpg';
      path = 'promo/${IdempotencyKey.generate().value}.$ext';
      await _client.storage
          .from('media')
          .uploadBinary(
            path,
            photo,
            fileOptions: FileOptions(contentType: d.photoType),
          );
    }
    final row = {
      'kind': d.kind,
      'title': d.title.trim(),
      'body': (d.body?.trim().isEmpty ?? true) ? null : d.body!.trim(),
      'photo_path': path,
      'video_url': d.kind == 'infomercial' ? d.videoUrl?.trim() : null,
      'link_url': (d.linkUrl?.trim().isEmpty ?? true)
          ? null
          : d.linkUrl!.trim(),
      'audience': [for (final a in d.audience) a.wire],
      'area_id': d.areaId,
    };
    if (old == null) {
      await _table.insert(row);
    } else {
      await _table.update(row).eq('id', old.id);
      final before = old.photoPath;
      if (photo != null && before != null) {
        await _client.storage.from('media').remove([before]);
      }
    }
  });

  Future<void> setActive(String id, {required bool active}) => _guard(
    () => _table.update({'is_active': active}).eq('id', id),
  );

  Future<void> delete(PromoRow p) => _guard(() async {
    await _table.delete().eq('id', p.id);
    final path = p.photoPath;
    if (path != null) await _client.storage.from('media').remove([path]);
  });
}

final promoAdminRepositoryProvider = Provider<PromoAdminRepository>(
  (ref) => PromoAdminRepository(ref.watch(supabaseClientProvider)),
);

final FutureProvider<List<PromoRow>> _promosProvider =
    FutureProvider.autoDispose<List<PromoRow>>(
      (ref) => ref.watch(promoAdminRepositoryProvider).list(),
    );

final FutureProvider<List<(int, String)>> _areasProvider =
    FutureProvider.autoDispose<List<(int, String)>>(
      (ref) => ref.watch(promoAdminRepositoryProvider).areas(),
    );

/// Admin → Ads & infomercials shown to riders and merchants while their
/// application waits for approval.
class PromoAdmin extends ConsumerWidget {
  const PromoAdmin({super.key});

  Future<void> _run(BuildContext context, Future<void> Function() job) async {
    try {
      await job();
    } on AppFailure catch (e) {
      if (context.mounted) showFailure(context, e);
    }
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref, [
    PromoRow? old,
  ]) async {
    final areas = ref.read(_areasProvider).value ?? const [];
    final draft = await showDialog<PromoDraft>(
      context: context,
      builder: (_) => PromoEditor(old: old, areas: areas),
    );
    if (draft == null || !context.mounted) return;
    await _run(context, () async {
      await ref.read(promoAdminRepositoryProvider).save(draft, old: old);
      ref.invalidate(_promosProvider);
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(_promosProvider);
    ref.watch(_areasProvider);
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
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Ads & infomercials',
                          style: context.bText(15, weight: FontWeight.w800),
                        ),
                        Text(
                          'Shown to riders and merchants while their '
                          'application waits. Ads need a picture; '
                          'infomercials are video links (YouTube, Facebook, '
                          'Vimeo, TikTok).',
                          style: context.bText(12, color: context.colors.s500),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: BSpace.md),
                  FilledButton.icon(
                    key: const Key('promo-add'),
                    onPressed: () => _edit(context, ref),
                    icon: const FaIcon(FA.plus, size: 13),
                    label: const Text('Add'),
                  ),
                ],
              ),
              const SizedBox(height: BSpace.md),
              list.when(
                skipError: false,
                loading: () => list.hasError
                    ? ErrorView(
                        message: failureText(
                          list.error!,
                          'Could not load ads.',
                        ),
                        onRetry: () async => ref.invalidate(_promosProvider),
                      )
                    : const SizedBox(height: 80, child: LoadingView()),
                error: (e, _) => ErrorView(
                  message: failureText(e, 'Could not load ads.'),
                  onRetry: () async => ref.invalidate(_promosProvider),
                ),
                data: (rows) => rows.isEmpty
                    ? Padding(
                        key: const Key('promo-empty'),
                        padding: const EdgeInsets.symmetric(
                          vertical: BSpace.lg,
                        ),
                        child: Center(
                          child: Text(
                            'No ads yet. Tap Add to make the first one.',
                            style: context.bText(
                              13,
                              color: context.colors.s500,
                            ),
                          ),
                        ),
                      )
                    : Column(
                        children: [
                          for (final p in rows)
                            _PromoTile(
                              promo: p,
                              areaName: _areaName(ref, p.areaId),
                              onEdit: () => _edit(context, ref, p),
                              onToggle: (v) => _run(context, () async {
                                await ref
                                    .read(promoAdminRepositoryProvider)
                                    .setActive(p.id, active: v);
                                ref.invalidate(_promosProvider);
                              }),
                              onDelete: () => _run(context, () async {
                                final yes = await showDialog<bool>(
                                  context: context,
                                  builder: (c) => AlertDialog(
                                    title: const Text('Delete this ad?'),
                                    content: Text(p.title),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(c, false),
                                        child: const Text('Cancel'),
                                      ),
                                      FilledButton(
                                        key: const Key('promo-delete-yes'),
                                        onPressed: () => Navigator.pop(c, true),
                                        child: const Text('Delete'),
                                      ),
                                    ],
                                  ),
                                );
                                if (!(yes ?? false)) return;
                                await ref
                                    .read(promoAdminRepositoryProvider)
                                    .delete(p);
                                ref.invalidate(_promosProvider);
                              }),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _areaName(WidgetRef ref, int? id) {
    if (id == null) return 'All areas';
    final areas = ref.read(_areasProvider).value ?? const <(int, String)>[];
    for (final (aid, name) in areas) {
      if (aid == id) return name;
    }
    return 'Area $id';
  }
}

class _PromoTile extends StatelessWidget {
  const _PromoTile({
    required this.promo,
    required this.areaName,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
  });

  final PromoRow promo;
  final String areaName;
  final VoidCallback onEdit;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final who = [
      if (promo.audience.contains(AppRole.deliveryRider)) 'Riders',
      if (promo.audience.contains(AppRole.merchant)) 'Merchants',
    ].join(' + ');
    return Container(
      key: Key('promo-row-${promo.id}'),
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: context.colors.s100)),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 72,
              height: 48,
              child: promo.photoUrl != null
                  ? Image.network(
                      promo.photoUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          ColoredBox(color: context.colors.mint),
                    )
                  : ColoredBox(
                      color: context.colors.mint,
                      child: Center(
                        child: FaIcon(
                          FA.play,
                          size: 14,
                          color: context.colors.green,
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(width: BSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  promo.title,
                  style: context.bText(13, weight: FontWeight.w700),
                ),
                Text(
                  '${promo.isVideo ? 'Infomercial' : 'Ad'} · $who · $areaName',
                  style: context.bText(11, color: context.colors.s500),
                ),
              ],
            ),
          ),
          Switch(
            key: Key('promo-active-${promo.id}'),
            value: promo.isActive,
            onChanged: onToggle,
          ),
          IconButton(
            key: Key('promo-edit-${promo.id}'),
            tooltip: 'Edit',
            onPressed: onEdit,
            icon: const FaIcon(FA.pen, size: 14),
          ),
          IconButton(
            key: Key('promo-delete-${promo.id}'),
            tooltip: 'Delete',
            onPressed: onDelete,
            icon: FaIcon(FA.trashCan, size: 14, color: context.colors.danger),
          ),
        ],
      ),
    );
  }
}

/// Add or edit one ad/infomercial. Returns a [PromoDraft], or null.
class PromoEditor extends StatefulWidget {
  const PromoEditor({required this.areas, this.old, super.key});

  final PromoRow? old;
  final List<(int, String)> areas;

  @override
  State<PromoEditor> createState() => _PromoEditorState();
}

class _PromoEditorState extends State<PromoEditor> {
  final _form = GlobalKey<FormState>();
  late String _kind = widget.old?.kind ?? 'ad';
  late final _title = TextEditingController(text: widget.old?.title);
  late final _body = TextEditingController(text: widget.old?.body);
  late final _video = TextEditingController(text: widget.old?.videoUrl);
  late final _link = TextEditingController(text: widget.old?.linkUrl);
  late final Set<AppRole> _audience = {
    ...?widget.old?.audience,
    if (widget.old == null) ...{AppRole.deliveryRider, AppRole.merchant},
  };
  late int? _area = widget.old?.areaId;
  WebpPhoto? _photo;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _video.dispose();
    _link.dispose();
    super.dispose();
  }

  bool get _hasPhoto => _photo != null || widget.old?.photoPath != null;

  Future<void> _pick() async {
    final p = await pickWebp(PhotoUse.banner);
    if (p != null && mounted) setState(() => _photo = p);
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    if (_audience.isEmpty) {
      setState(() => _error = 'Pick riders, merchants or both.');
      return;
    }
    if (_kind == 'ad' && !_hasPhoto) {
      setState(() => _error = 'An ad needs a picture.');
      return;
    }
    Navigator.pop(
      context,
      PromoDraft(
        kind: _kind,
        title: _title.text,
        body: _body.text,
        videoUrl: _video.text,
        linkUrl: _link.text,
        audience: _audience,
        areaId: _area,
        photo: _photo?.bytes,
        photoType: _photo?.mimeType,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final picture = _photo != null
        ? Image.memory(_photo!.bytes, height: 120, fit: BoxFit.cover)
        : widget.old?.photoUrl != null
        ? Image.network(
            widget.old!.photoUrl!,
            height: 120,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const SizedBox(height: 120),
          )
        : null;
    return AlertDialog(
      title: Text(widget.old == null ? 'New ad or infomercial' : 'Edit'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<String>(
                  key: const Key('promo-kind'),
                  segments: const [
                    ButtonSegment(value: 'ad', label: Text('Ad')),
                    ButtonSegment(
                      value: 'infomercial',
                      label: Text('Infomercial'),
                    ),
                  ],
                  selected: {_kind},
                  onSelectionChanged: (v) => setState(() => _kind = v.first),
                ),
                const SizedBox(height: BSpace.md),
                TextFormField(
                  key: const Key('promo-title'),
                  controller: _title,
                  maxLength: 80,
                  decoration: const InputDecoration(labelText: 'Title'),
                  validator: (v) => (v ?? '').trim().length < 2
                      ? 'Write a title (2+ letters).'
                      : null,
                ),
                TextFormField(
                  key: const Key('promo-body'),
                  controller: _body,
                  maxLength: 300,
                  maxLines: 3,
                  minLines: 1,
                  decoration: const InputDecoration(
                    labelText: 'Short text (optional)',
                  ),
                ),
                if (_kind == 'infomercial')
                  TextFormField(
                    key: const Key('promo-video'),
                    controller: _video,
                    decoration: const InputDecoration(
                      labelText: 'Video link',
                      hintText: 'https://www.youtube.com/watch?v=...',
                    ),
                    validator: (v) =>
                        promoVideoPattern.hasMatch((v ?? '').trim()) &&
                            (v ?? '').trim().length <= 300
                        ? null
                        : 'Use a YouTube, Facebook, Vimeo or TikTok link.',
                  ),
                TextFormField(
                  key: const Key('promo-link'),
                  controller: _link,
                  decoration: const InputDecoration(
                    labelText: 'Learn more link (optional)',
                    hintText: 'https://...',
                  ),
                  validator: (v) {
                    final t = (v ?? '').trim();
                    if (t.isEmpty) return null;
                    final u = Uri.tryParse(t);
                    return u != null && u.scheme == 'https' && u.host.isNotEmpty
                        ? null
                        : 'Use a full https:// link.';
                  },
                ),
                const SizedBox(height: BSpace.md),
                Text(
                  'Who sees it',
                  style: context.bText(12, weight: FontWeight.w700),
                ),
                CheckboxListTile(
                  key: const Key('promo-riders'),
                  contentPadding: EdgeInsets.zero,
                  value: _audience.contains(AppRole.deliveryRider),
                  title: const Text('Riders waiting for approval'),
                  onChanged: (v) => setState(
                    () => (v ?? false)
                        ? _audience.add(AppRole.deliveryRider)
                        : _audience.remove(AppRole.deliveryRider),
                  ),
                ),
                CheckboxListTile(
                  key: const Key('promo-merchants'),
                  contentPadding: EdgeInsets.zero,
                  value: _audience.contains(AppRole.merchant),
                  title: const Text('Merchants waiting for approval'),
                  onChanged: (v) => setState(
                    () => (v ?? false)
                        ? _audience.add(AppRole.merchant)
                        : _audience.remove(AppRole.merchant),
                  ),
                ),
                DropdownButtonFormField<int?>(
                  key: const Key('promo-area'),
                  initialValue: _area,
                  decoration: const InputDecoration(labelText: 'Where'),
                  items: [
                    const DropdownMenuItem(child: Text('All areas')),
                    for (final (id, name) in widget.areas)
                      DropdownMenuItem(value: id, child: Text(name)),
                  ],
                  onChanged: (v) => setState(() => _area = v),
                ),
                const SizedBox(height: BSpace.md),
                if (picture != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: picture,
                  ),
                TextButton.icon(
                  key: const Key('promo-photo'),
                  onPressed: _pick,
                  icon: const FaIcon(FA.image, size: 13),
                  label: Text(
                    _hasPhoto
                        ? 'Change picture'
                        : _kind == 'ad'
                        ? 'Upload picture (required)'
                        : 'Upload cover picture (optional)',
                  ),
                ),
                if (_error != null)
                  Text(
                    _error!,
                    key: const Key('promo-error'),
                    style: context.bText(12, color: context.colors.danger),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('promo-save'),
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
