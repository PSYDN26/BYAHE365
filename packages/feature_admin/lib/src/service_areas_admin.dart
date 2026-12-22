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
                            style: bText(15, weight: FontWeight.w800),
                          ),
                          Text(
                            'Pick-up, drop-off and new stores must be inside an '
                            'active area. Changes apply to new quotes at once.',
                            style: bText(12, color: BColors.s500),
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
                      center: kCalapanCenter,
                      zoom: 8.5,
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
                        style: bText(13, color: BColors.s500),
                      ),
                    ),
                  )
                else
                  for (final row in rows)
                    Container(
                      key: Key('area-row-${row.id}'),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: const BoxDecoration(
                        border: Border(top: BorderSide(color: BColors.s100)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  row.name,
                                  style: bText(14, weight: FontWeight.w700),
                                ),
                                Text(
                                  '${row.areaKm2.toStringAsFixed(1)} km² · '
                                  '${row.isActive ? 'Active' : 'Off'}',
                                  style: bText(12, color: BColors.s500),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Redraw',
                            icon: const FaIcon(
                              FA.pen,
                              size: 14,
                              color: BColors.s500,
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
        ],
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
                style: bText(12, color: BColors.s500),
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
