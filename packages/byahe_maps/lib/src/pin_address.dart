import 'dart:async';

import 'package:byahe_ui/byahe_ui.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

/// What is at a map pin, from `core.address_at` (our own data: official
/// barangay outlines and OpenStreetMap streets). House numbers are rarely
/// mapped, so people still type theirs.
@immutable
class PinAddress {
  const PinAddress({
    required this.barangayCode,
    required this.barangay,
    required this.cityCode,
    required this.city,
    required this.inService,
    required this.barangays,
    this.houseNumber,
    this.street,
    this.near,
  });

  factory PinAddress.fromJson(Map<String, dynamic> j) => PinAddress(
    barangayCode: j['barangay_code'] as String,
    barangay: j['barangay'] as String,
    cityCode: j['city_code'] as String,
    city: j['city'] as String,
    inService: j['in_service'] as bool,
    barangays: {...(j['barangays'] as List<dynamic>).cast<String>()},
    houseNumber: j['house_number'] as String?,
    street: j['street'] as String?,
    near: j['near'] as String?,
  );

  final String barangayCode;
  final String barangay;
  final String cityCode;
  final String city;
  final bool inService;

  /// Barangay codes that go with this pin: the one it is in, plus neighbours
  /// within the 150 m margin (outlines are not exact at the edges).
  final Set<String> barangays;
  final String? houseNumber;
  final String? street;
  final String? near;

  /// "12-A J.P. Rizal Street", or null when no street is mapped here.
  String? get streetLine {
    final s = street;
    if (s == null) return null;
    final n = houseNumber;
    return n == null ? s : '$n $s';
  }

  String get area => '$barangay, $city';

  String get oneLine => [?streetLine, area].join(', ');

  /// True when [typed] does not mention the street the pin is on. Only a
  /// hint: a mapped street can be missing or have another local name.
  bool streetDiffers(String typed) {
    final s = street;
    if (s == null || typed.trim().isEmpty) return false;
    final have = _words(typed);
    final want = _words(s);
    return want.isNotEmpty && !want.any(have.contains);
  }

  static const _generic = {
    'street', 'road', 'avenue', 'highway', 'extension', 'drive', 'lane', //
    'boulevard', 'barangay', 'national', 'provincial', 'house', 'purok',
  };

  static Set<String> _words(String text) => {
    for (final w in text.toLowerCase().split(RegExp('[^a-z0-9ñ]+')))
      if (w.length >= 3 && !_generic.contains(w)) w,
  };
}

/// Finds the address of a point. Null = nothing we know there (sea, or outside
/// the province). Throws on network errors.
typedef PinAddressFinder = Future<PinAddress?> Function(LatLng at);

/// The address under the pin. Looks it up when the map has stopped moving for
/// [wait]; older answers that arrive late are dropped.
class PinAddressBar extends StatefulWidget {
  const PinAddressBar({
    required this.at,
    required this.find,
    this.wait = const Duration(milliseconds: 450),
    super.key,
  });

  final ValueNotifier<LatLng> at;
  final PinAddressFinder find;
  final Duration wait;

  @override
  State<PinAddressBar> createState() => _PinAddressBarState();
}

enum _Look { loading, found, nothing, error }

class _PinAddressBarState extends State<PinAddressBar> {
  Timer? _timer;
  int _ticket = 0;
  _Look _look = _Look.loading;
  PinAddress? _address;

  @override
  void initState() {
    super.initState();
    widget.at.addListener(_moved);
    _timer = Timer(widget.wait, () => unawaited(_run()));
  }

  @override
  void dispose() {
    widget.at.removeListener(_moved);
    _timer?.cancel();
    super.dispose();
  }

  void _moved() {
    _ticket++;
    _timer?.cancel();
    _timer = Timer(widget.wait, () => unawaited(_run()));
    // The map can report a move while it is being laid out.
    if (_look != _Look.loading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && (_timer?.isActive ?? false)) {
          setState(() => _look = _Look.loading);
        }
      });
    }
  }

  Future<void> _run() async {
    final ticket = ++_ticket;
    if (_look != _Look.loading) setState(() => _look = _Look.loading);
    PinAddress? found;
    var look = _Look.error;
    try {
      found = await widget.find(widget.at.value);
      look = found == null ? _Look.nothing : _Look.found;
    } on Object {
      // Shown as "could not check"; the form and the server check again.
    }
    if (!mounted || ticket != _ticket) return;
    setState(() {
      _address = found;
      _look = look;
    });
  }

  @override
  Widget build(BuildContext context) {
    final a = _address;
    final (title, detail) = switch (_look) {
      _Look.loading => ('Finding the address…', null),
      _Look.nothing => (
        'No address found here',
        'Move the pin to land, near a barangay.',
      ),
      _Look.error => (
        'Could not check the address',
        'Check your connection. You can still use this spot.',
      ),
      _Look.found => (
        a!.streetLine ?? 'Unnamed street',
        [a.area, if (a.near case final n?) 'Near $n'].join('\n'),
      ),
    };
    return Card(
      key: const Key('pin-address'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(BSpace.md),
        child: Semantics(
          liveRegion: true,
          child: Row(
            children: [
              if (_look == _Look.loading)
                const SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                const Icon(Icons.location_on_rounded, color: BColors.orange),
              const SizedBox(width: BSpace.md),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: bText(14, weight: FontWeight.w800)),
                    if (detail != null)
                      Text(
                        detail,
                        style: bText(12, color: BColors.s600, height: 1.4),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
