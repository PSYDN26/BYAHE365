import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_maps/byahe_maps.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_admin/src/admin_data.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

final serviceAreasAdminProvider = FutureProvider<List<ServiceAreaRow>>(
  (ref) => ref.watch(adminRepositoryProvider).serviceAreas(),
);

List<AreaPolygon> _polygonsOf(ServiceAreaRow row) => ServiceAreaMap.fromRows([
  {'geojson': row.geojson},
]).polygons;

final dispatchSettingsProvider = FutureProvider<DispatchSettings>(
  (ref) => ref.watch(adminRepositoryProvider).dispatchSettings(),
);

const _serviceNames = {
  'food': 'Food',
  'pasalubong': 'Pasalubong',
  'express': 'Express',
};

/// Admin: where we deliver (ENH-002). Managers and up.
class ServiceAreasAdmin extends ConsumerWidget {
  const ServiceAreasAdmin({super.key});

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref, [
    ServiceAreaRow? row,
  ]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ServiceAreaEditor(existing: row)),
    );
    if (saved ?? false) {
      ref
        ..invalidate(serviceAreasAdminProvider)
        ..invalidate(serviceAreaProvider);
    }
  }

  Future<void> _rules(
    BuildContext context,
    WidgetRef ref,
    ServiceAreaRow row,
  ) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => AreaRulesDialog(row: row),
    );
    if (saved ?? false) ref.invalidate(serviceAreasAdminProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(serviceAreasAdminProvider);
    return list.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: failureText(e, 'Could not load service areas.'),
        onRetry: () async => ref.invalidate(serviceAreasAdminProvider),
      ),
      data: (rows) => ListView(
        padding: const EdgeInsets.all(BSpace.lg),
        children: [
          BCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const IconTile(FA.mapLocationDot, size: 38, iconSize: 15),
                    const SizedBox(width: BSpace.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Service areas',
                            style: context.bText(15, weight: FontWeight.w800),
                          ),
                          Text(
                            'Pick-up, drop-off and new stores must be inside an '
                            'active area. Changes apply to new quotes at once.',
                            style: context.bText(
                              12,
                              color: context.colors.s500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: BSpace.md),
                    ActionButton(
                      key: const Key('area-add'),
                      label: 'Add area',
                      expand: false,
                      icon: Icons.add_rounded,
                      onPressed: () => _edit(context, ref),
                    ),
                  ],
                ),
                const SizedBox(height: BSpace.md),
                SizedBox(
                  height: 280,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(BRadius.control),
                    child: ByaheMap(
                      center: kProvinceCenter,
                      zoom: 8,
                      children: [
                        PolygonLayer(
                          polygons: [
                            for (final row in rows)
                              for (final p in _polygonsOf(row))
                                Polygon(
                                  points: p.outer,
                                  holePointsList: p.holes,
                                  color:
                                      (row.isActive
                                              ? BColors.green
                                              : BColors.s400)
                                          .withValues(alpha: 0.12),
                                  borderColor: row.isActive
                                      ? BColors.green
                                      : BColors.s400,
                                  borderStrokeWidth: 2,
                                ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: BSpace.md),
                if (rows.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: BSpace.lg),
                    child: Center(
                      child: Text(
                        'No service areas yet. Deliveries are off until you add one.',
                        style: context.bText(13, color: context.colors.s500),
                      ),
                    ),
                  )
                else
                  for (final row in rows)
                    Container(
                      key: Key('area-row-${row.id}'),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(color: context.colors.s100),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  row.name,
                                  style: context.bText(
                                    14,
                                    weight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  '${row.areaKm2.toStringAsFixed(1)} km² · '
                                  '${row.isActive ? 'Active' : 'Off'}',
                                  style: context.bText(
                                    12,
                                    color: context.colors.s500,
                                  ),
                                ),
                                Text(
                                  key: Key('area-rules-${row.id}'),
                                  '${[for (final s in _serviceNames.keys)
                                    if (row.services.contains(s)) _serviceNames[s]].join(', ')}'
                                  ' · ${row.hoursText}'
                                  ' · ${row.ridersOnline} rider'
                                  '${row.ridersOnline == 1 ? '' : 's'} online',
                                  style: context.bText(
                                    12,
                                    color: context.colors.s500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            key: Key('area-edit-rules-${row.id}'),
                            tooltip: 'Services and hours',
                            icon: FaIcon(
                              FA.clock,
                              size: 14,
                              color: context.colors.s500,
                            ),
                            onPressed: () => _rules(context, ref, row),
                          ),
                          IconButton(
                            tooltip: 'Redraw',
                            icon: FaIcon(
                              FA.pen,
                              size: 14,
                              color: context.colors.s500,
                            ),
                            onPressed: () => _edit(context, ref, row),
                          ),
                          Switch(
                            key: Key('area-active-${row.id}'),
                            value: row.isActive,
                            onChanged: (v) async {
                              try {
                                await ref
                                    .read(adminRepositoryProvider)
                                    .setServiceAreaActive(row.id, active: v);
                                ref
                                  ..invalidate(serviceAreasAdminProvider)
                                  ..invalidate(serviceAreaProvider);
                              } on AppFailure catch (e) {
                                if (context.mounted) showFailure(context, e);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(height: BSpace.lg),
          const DispatchSettingsCard(),
        ],
      ),
    );
  }
}

/// Services and opening hours of one area.
class AreaRulesDialog extends ConsumerStatefulWidget {
  const AreaRulesDialog({required this.row, super.key});

  final ServiceAreaRow row;

  @override
  ConsumerState<AreaRulesDialog> createState() => _AreaRulesDialogState();
}

class _AreaRulesDialogState extends ConsumerState<AreaRulesDialog> {
  late final Set<String> _services = {...widget.row.services};
  late bool _allDay = widget.row.opensAt == null;
  late final _opens = TextEditingController(
    text: widget.row.opensAt ?? '06:00',
  );
  late final _closes = TextEditingController(
    text: widget.row.closesAt ?? '22:00',
  );
  bool _busy = false;

  static final _time = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

  @override
  void dispose() {
    _opens.dispose();
    _closes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_services.isEmpty) {
      showFailure(context, const RejectedFailure('Pick at least one service.'));
      return;
    }
    final opens = _opens.text.trim();
    final closes = _closes.text.trim();
    if (!_allDay &&
        (!_time.hasMatch(opens) ||
            !_time.hasMatch(closes) ||
            opens == closes)) {
      showFailure(
        context,
        const RejectedFailure(
          'Use 24-hour times like 06:00 and 22:00, and make them different.',
        ),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(adminRepositoryProvider)
          .setServiceAreaRules(
            widget.row.id,
            services: _services,
            opensAt: _allDay ? null : opens,
            closesAt: _allDay ? null : closes,
          );
      if (mounted) Navigator.of(context).pop(true);
    } on AppFailure catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showFailure(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.row.name),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Services in this area',
            style: context.bText(13, weight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              for (final e in _serviceNames.entries)
                FilterChip(
                  key: Key('rules-service-${e.key}'),
                  label: Text(e.value),
                  selected: _services.contains(e.key),
                  onSelected: (v) => setState(
                    () => v ? _services.add(e.key) : _services.remove(e.key),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            key: const Key('rules-all-day'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Open all day'),
            value: _allDay,
            onChanged: (v) => setState(() => _allDay = v),
          ),
          if (!_allDay)
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('rules-opens'),
                    controller: _opens,
                    decoration: const InputDecoration(labelText: 'Opens'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: const Key('rules-closes'),
                    controller: _closes,
                    decoration: const InputDecoration(labelText: 'Closes'),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 6),
          Text(
            'Manila time. Closing after midnight is OK (for example 18:00 to 02:00).',
            style: context.bText(11, color: context.colors.s500),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        child: const Text('Cancel'),
      ),
      ActionButton(
        key: const Key('rules-save'),
        label: 'Save',
        expand: false,
        onPressed: _busy ? null : _save,
      ),
    ],
  );
}

/// Pause orders when no rider is online, and how far riders see jobs.
class DispatchSettingsCard extends ConsumerStatefulWidget {
  const DispatchSettingsCard({super.key});

  @override
  ConsumerState<DispatchSettingsCard> createState() =>
      _DispatchSettingsCardState();
}

class _DispatchSettingsCardState extends ConsumerState<DispatchSettingsCard> {
  bool? _pause;
  double? _radiusKm;
  int? _answerMin;
  bool _busy = false;

  Future<void> _save(DispatchSettings current) async {
    setState(() => _busy = true);
    try {
      await ref
          .read(adminRepositoryProvider)
          .saveDispatchSettings(
            pauseWithoutRiders: _pause ?? current.pauseWithoutRiders,
            riderJobRadiusM:
                ((_radiusKm ?? current.riderJobRadiusM / 1000) * 1000).round(),
            storeAnswerMinutes: _answerMin ?? current.storeAnswerMinutes,
          );
      ref.invalidate(dispatchSettingsProvider);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Saved.')));
      }
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(dispatchSettingsProvider);
    return BCard(
      key: const Key('dispatch-settings'),
      padding: const EdgeInsets.all(18),
      child: settings.when(
        skipError: false,
        loading: () => settings.hasError
            ? ErrorView(
                message: failureText(settings.error!, 'Could not load rules.'),
                onRetry: () async => ref.invalidate(dispatchSettingsProvider),
              )
            : const SizedBox(height: 80, child: LoadingView()),
        error: (e, _) => ErrorView(
          message: failureText(e, 'Could not load rules.'),
          onRetry: () async => ref.invalidate(dispatchSettingsProvider),
        ),
        data: (s) {
          final pause = _pause ?? s.pauseWithoutRiders;
          final km = _radiusKm ?? s.riderJobRadiusM / 1000;
          final answer = _answerMin ?? s.storeAnswerMinutes;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Riders and dispatch',
                style: context.bText(15, weight: FontWeight.w800),
              ),
              SwitchListTile(
                key: const Key('dispatch-pause'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Pause new orders when no rider is online'),
                subtitle: const Text(
                  'Customers see a clear message instead of waiting for a '
                  'rider who never comes.',
                ),
                value: pause,
                onChanged: (v) => setState(() => _pause = v),
              ),
              Text(
                'Riders see jobs within ${km.toStringAsFixed(km == km.roundToDouble() ? 0 : 1)} km of them',
                key: const Key('dispatch-radius-label'),
                style: context.bText(13),
              ),
              Slider(
                key: const Key('dispatch-radius'),
                value: km.clamp(1, 30),
                min: 1,
                max: 30,
                divisions: 58,
                onChanged: (v) => setState(() => _radiusKm = v),
              ),
              Text(
                'Decline an order when the store does not answer in '
                '$answer minutes',
                key: const Key('dispatch-answer-label'),
                style: context.bText(13),
              ),
              Slider(
                key: const Key('dispatch-answer'),
                value: answer.clamp(3, 60).toDouble(),
                min: 3,
                max: 60,
                divisions: 57,
                onChanged: (v) => setState(() => _answerMin = v.round()),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: ActionButton(
                  key: const Key('dispatch-save'),
                  label: 'Save rules',
                  expand: false,
                  onPressed: _busy ? null : () => _save(s),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Draw an area by tapping its corners on the map, then save.
class ServiceAreaEditor extends ConsumerStatefulWidget {
  const ServiceAreaEditor({this.existing, super.key});

  final ServiceAreaRow? existing;

  @override
  ConsumerState<ServiceAreaEditor> createState() => _ServiceAreaEditorState();
}

class _ServiceAreaEditorState extends ConsumerState<ServiceAreaEditor> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final List<LatLng> _points = _startPoints();
  late final int _parts = widget.existing == null
      ? 0
      : _polygonsOf(widget.existing!).length;

  List<LatLng> _startPoints() {
    final row = widget.existing;
    if (row == null) return [];
    final polys = _polygonsOf(row);
    if (polys.isEmpty) return [];
    final ring = [...polys.first.outer];
    if (ring.length > 1 && ring.first == ring.last) ring.removeLast();
    return ring;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().length < 2) {
      showFailure(context, const RejectedFailure('Give the area a name.'));
      return;
    }
    if (_points.length < 3) {
      showFailure(
        context,
        const RejectedFailure('Tap at least 3 corners on the map.'),
      );
      return;
    }
    try {
      await ref
          .read(adminRepositoryProvider)
          .saveServiceArea(
            id: widget.existing?.id,
            name: _name.text,
            ring: [
              for (final p in _points) (lat: p.latitude, lng: p.longitude),
            ],
            active: widget.existing?.isActive ?? true,
          );
      if (mounted) Navigator.of(context).pop(true);
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.existing == null ? 'Add service area' : 'Redraw area'),
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(BSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('area-name'),
                controller: _name,
                maxLength: 80,
                decoration: const InputDecoration(labelText: 'Area name'),
              ),
              Text(
                _parts > 1
                    ? 'This area has $_parts parts. Saving keeps only the '
                          'outline below (${_points.length} corners).'
                    : 'Tap the map to add corners in order around the area. '
                          '${_points.length} corners so far.',
                key: const Key('area-help'),
                style: context.bText(12, color: context.colors.s500),
              ),
            ],
          ),
        ),
        Expanded(
          child: ByaheMap(
            center: _points.isEmpty ? kCalapanCenter : _points.first,
            zoom: _points.isEmpty ? 10 : 9,
            onTap: (p) => setState(() => _points.add(p)),
            children: [
              if (_points.length >= 3)
                PolygonLayer(
                  polygons: [
                    Polygon(
                      points: _points,
                      color: BColors.green.withValues(alpha: 0.15),
                      borderColor: BColors.green,
                      borderStrokeWidth: 2,
                    ),
                  ],
                )
              else if (_points.length == 2)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: _points,
                      color: BColors.green,
                      strokeWidth: 2,
                    ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  for (final p in _points)
                    Marker(
                      point: p,
                      width: 14,
                      height: 14,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(color: BColors.green, width: 3),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(BSpace.lg),
            child: Row(
              children: [
                TextButton.icon(
                  key: const Key('area-undo'),
                  onPressed: _points.isEmpty
                      ? null
                      : () => setState(_points.removeLast),
                  icon: const Icon(Icons.undo_rounded),
                  label: const Text('Undo'),
                ),
                TextButton.icon(
                  key: const Key('area-clear'),
                  onPressed: _points.isEmpty
                      ? null
                      : () => setState(_points.clear),
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('Clear'),
                ),
                const Spacer(),
                ActionButton(
                  key: const Key('area-save'),
                  label: 'Save area',
                  expand: false,
                  onPressed: _points.length >= 3 ? _save : null,
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
