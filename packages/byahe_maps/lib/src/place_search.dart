import 'dart:async';

import 'package:byahe_ui/byahe_ui.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

/// One place search result (ENH-003). Data from OpenStreetMap.
@immutable
class PlaceHit {
  const PlaceHit({
    required this.id,
    required this.name,
    required this.point,
    this.subtitle,
    this.distanceM,
    this.source = 'osm',
  });

  factory PlaceHit.fromRow(Map<String, dynamic> r) => PlaceHit(
    id: r['id'] as String,
    name: r['name'] as String,
    subtitle: r['subtitle'] as String?,
    point: LatLng((r['lat'] as num).toDouble(), (r['lng'] as num).toDouble()),
    distanceM: (r['distance_m'] as num?)?.toInt(),
    source: r['source'] as String? ?? 'osm',
  );

  final String id;
  final String name;
  final String? subtitle;
  final LatLng point;
  final int? distanceM;

  /// `osm` (OpenStreetMap), `community` (approved Byahe365 suggestion) or
  /// `street` (a street or house number, which nobody can report).
  final String source;
  bool get isStreet => source == 'street';

  String? get distanceText {
    final d = distanceM;
    if (d == null) return null;
    return d < 1000 ? '$d m' : '${(d / 1000).toStringAsFixed(1)} km';
  }
}

/// Finds places by name near a point. Throws on network errors.
typedef PlaceSearcher = Future<List<PlaceHit>> Function(
  String query,
  LatLng near,
);

/// Search field with a result list, for the pin picker. Waits [debounce]
/// after typing, then searches. Picking a result calls [onPicked].
class PlaceSearchBox extends StatefulWidget {
  const PlaceSearchBox({
    required this.search,
    required this.near,
    required this.onPicked,
    this.onSuggest,
    this.onReport,
    this.debounce = const Duration(milliseconds: 350),
    super.key,
  });

  /// "Suggest a missing place" (ENH-004). Hidden when null.
  final VoidCallback? onSuggest;

  /// "Report a wrong place" on a result. Hidden when null.
  final ValueChanged<PlaceHit>? onReport;

  final PlaceSearcher search;
  final LatLng Function() near;
  final ValueChanged<PlaceHit> onPicked;
  final Duration debounce;

  @override
  State<PlaceSearchBox> createState() => _PlaceSearchBoxState();
}

enum _Phase { idle, loading, results, empty, error }

class _PlaceSearchBoxState extends State<PlaceSearchBox> {
  final _text = TextEditingController();
  Timer? _wait;
  _Phase _phase = _Phase.idle;
  List<PlaceHit> _hits = const [];
  int _ticket = 0;

  @override
  void dispose() {
    _wait?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _changed(String value) {
    _wait?.cancel();
    if (value.trim().length < 2) {
      _ticket++;
      setState(() {
        _phase = _Phase.idle;
        _hits = const [];
      });
      return;
    }
    _wait = Timer(widget.debounce, () => unawaited(_run(value.trim())));
  }

  Future<void> _run(String q) async {
    final ticket = ++_ticket;
    setState(() => _phase = _Phase.loading);
    try {
      final hits = await widget.search(q, widget.near());
      if (!mounted || ticket != _ticket) return;
      setState(() {
        _hits = hits;
        _phase = hits.isEmpty ? _Phase.empty : _Phase.results;
      });
    } on Object {
      if (!mounted || ticket != _ticket) return;
      setState(() => _phase = _Phase.error);
    }
  }

  void _pick(PlaceHit hit) {
    _ticket++;
    _text.text = hit.name;
    FocusScope.of(context).unfocus();
    setState(() {
      _phase = _Phase.idle;
      _hits = const [];
    });
    widget.onPicked(hit);
  }

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('place-search'),
          controller: _text,
          onChanged: _changed,
          textInputAction: TextInputAction.search,
          onSubmitted: (v) {
            _wait?.cancel();
            if (v.trim().length >= 2) unawaited(_run(v.trim()));
          },
          decoration: InputDecoration(
            hintText: 'Search a street, landmark or store',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _phase == _Phase.loading
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : _text.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      _text.clear();
                      _changed('');
                    },
                  ),
            isDense: true,
          ),
        ),
        switch (_phase) {
          _Phase.idle || _Phase.loading => const SizedBox.shrink(),
          _Phase.empty => Padding(
            key: const Key('place-search-empty'),
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'No match. Move the map to the spot by hand.',
                  style: small,
                ),
                if (widget.onSuggest case final suggest?)
                  TextButton.icon(
                    key: const Key('place-suggest'),
                    onPressed: suggest,
                    icon: const Icon(Icons.add_location_alt_outlined, size: 18),
                    label: const Text('Suggest this place'),
                  ),
              ],
            ),
          ),
          _Phase.error => Padding(
            key: const Key('place-search-error'),
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Search is not working right now. Move the map to the spot by '
              'hand.',
              style: small?.copyWith(color: BColors.orangeText),
            ),
          ),
          _Phase.results => ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 260),
            child: ListView(
              key: const Key('place-search-results'),
              shrinkWrap: true,
              padding: const EdgeInsets.only(top: 4),
              children: [
                for (final h in _hits)
                  ListTile(
                    key: Key('place-hit-${h.id}'),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.place_outlined,
                      color: BColors.green,
                    ),
                    title: Text(h.name),
                    subtitle: h.subtitle == null ? null : Text(h.subtitle!),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (h.distanceText case final d?) Text(d, style: small),
                        if (widget.onReport case final report? when !h.isStreet)
                          IconButton(
                            key: Key('place-report-${h.id}'),
                            tooltip: 'Report a problem',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.flag_outlined, size: 18),
                            onPressed: () => report(h),
                          ),
                      ],
                    ),
                    onTap: () => _pick(h),
                  ),
                if (widget.onSuggest case final suggest?)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const Key('place-suggest'),
                      onPressed: suggest,
                      icon: const Icon(
                        Icons.add_location_alt_outlined,
                        size: 18,
                      ),
                      label: const Text('Missing a place? Suggest it'),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Place data © OpenStreetMap contributors and Byahe365 '
                    'users',
                    style: small?.copyWith(fontSize: 10),
                  ),
                ),
              ],
            ),
          ),
        },
      ],
    );
  }
}
