import 'dart:async';

import 'package:byahe_maps/byahe_maps.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/src/data/place_search.dart';
import 'package:feature_profile/src/data/profile_providers.dart';
import 'package:feature_profile/src/domain/models.dart';
import 'package:feature_profile/src/presentation/suggest_place.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// City code of a 10-digit PSGC barangay code (e.g. 1705205001 -> 1705205000).
String cityCodeOf(String barangayCode) => '${barangayCode.substring(0, 7)}000';

/// Device location for "Use my current location". Tests replace it.
final pinLocationSourceProvider = Provider<LocationSource>(
  (ref) => const DeviceLocationSource(),
);

/// Opens the pin picker with everything it needs: service area, place search
/// and the address under the pin. Use this, not [PinPickerScreen.open], so
/// every screen shows the same map.
Future<LatLng?> pickPinOnMap(
  BuildContext context,
  WidgetRef ref, {
  LatLng? initial,
  double? initialZoom,
  String? startNote,
  String title = 'Pin the exact spot',
  bool startWithMyLocation = false,
  LocationSource? locationSource,
}) async {
  final area = await ref.read(serviceAreaProvider.future);
  if (!context.mounted) return null;
  return PinPickerScreen.open(
    context,
    initial: initial,
    initialZoom: initialZoom,
    startNote: startNote,
    title: title,
    startWithMyLocation: startWithMyLocation,
    locationSource: locationSource ?? ref.read(pinLocationSourceProvider),
    serviceArea: area,
    placeSearch: ref.read(placeSearchProvider),
    onSuggestPlace: openSuggestPlace,
    onReportPlace: openReportPlace,
    addressAt: ref.read(pinAddressProvider),
  );
}

/// One address made of a map pin, city, barangay and street that must agree
/// (B365-071). The pin fills the fields. A barangay that does not go with the
/// pin blocks saving; the server checks the same (`pin_address_mismatch`).
class PinnedAddressController extends ChangeNotifier {
  PinnedAddressController({
    String street = '',
    String? landmark,
    this.barangayCode,
    this.pin,
  }) : cityCode = barangayCode == null ? null : cityCodeOf(barangayCode),
       street = TextEditingController(text: street),
       landmark = TextEditingController(text: landmark ?? ''),
       _savedStreet = street.trim(),
       _savedLandmark = (landmark ?? '').trim() {
    this.street.addListener(notifyListeners);
  }

  /// House number and street. The person can always edit it.
  final TextEditingController street;
  final TextEditingController landmark;
  String? cityCode;
  String? barangayCode;
  LatLng? pin;

  /// What is at the pin. Null while loading, offline, or nothing known there.
  PinAddress? found;
  bool looking = false;
  bool _nothingThere = false;
  bool _disposed = false;
  int _ticket = 0;
  Future<void>? _lookup;

  /// Text of the saved address this form was opened with.
  final String _savedStreet;
  final String _savedLandmark;
  String? _filledStreet;
  String? _filledLandmark;

  @override
  void dispose() {
    _disposed = true;
    street.dispose();
    landmark.dispose();
    super.dispose();
  }

  /// Puts the pin at [at] and fills the fields from it.
  Future<void> setPin(LatLng at, PinAddressFinder find) {
    pin = at;
    return _lookup = _look(at, find, fill: true);
  }

  /// Checks a saved address against its pin without changing any field.
  Future<void> check(PinAddressFinder find) async {
    if (pin case final at?) await (_lookup = _look(at, find, fill: false));
  }

  Future<void> _look(
    LatLng at,
    PinAddressFinder find, {
    required bool fill,
  }) async {
    final ticket = ++_ticket;
    looking = true;
    found = null;
    _nothingThere = false;
    notifyListeners();
    PinAddress? result;
    var nothing = false;
    try {
      result = await find(at);
      nothing = result == null;
    } on Object {
      // Offline: the person fills the fields and the server checks them.
    }
    if (_disposed || ticket != _ticket) return;
    looking = false;
    found = result;
    _nothingThere = nothing;
    if (fill && result != null && result.inService) _fill(result);
    notifyListeners();
  }

  void _fill(PinAddress a) {
    // Near an edge the person's own choice of neighbour barangay stays.
    final otherBarangay = !a.barangays.contains(barangayCode);
    if (otherBarangay) {
      cityCode = a.cityCode;
      barangayCode = a.barangayCode;
    }
    // Text the person typed stays. Text we filled follows the pin. A saved
    // address nobody edited stays for a small move of the pin and is replaced
    // when the pin goes to another street or barangay.
    final typed = street.text.trim();
    final moved = otherBarangay || a.streetDiffers(typed);
    if (typed.isEmpty ||
        typed == _filledStreet ||
        (moved && typed == _savedStreet)) {
      _filledStreet = a.streetLine ?? '';
      street.text = _filledStreet!;
    }
    final mark = landmark.text.trim();
    if (mark.isEmpty ||
        mark == _filledLandmark ||
        (moved && mark == _savedLandmark)) {
      _filledLandmark = a.near == null ? '' : 'Near ${a.near}';
      landmark.text = _filledLandmark!;
    }
  }

  void chooseCity(String? code) {
    if (code == cityCode) return;
    cityCode = code;
    barangayCode = null;
    notifyListeners();
  }

  void chooseBarangay(String? code) {
    barangayCode = code;
    notifyListeners();
  }

  /// Takes the city and barangay the pin is in.
  void useBarangayOfPin() {
    final a = found;
    if (a == null || !a.inService) return;
    cityCode = a.cityCode;
    barangayCode = a.barangayCode;
    notifyListeners();
  }

  /// Takes the street the pin is on; the person adds the house number.
  void useStreetOfPin() {
    final line = found?.streetLine;
    if (line == null) return;
    _filledStreet = line;
    street.text = line;
  }

  bool get barangayDiffers {
    final a = found;
    final chosen = barangayCode;
    return a != null &&
        a.inService &&
        chosen != null &&
        !a.barangays.contains(chosen);
  }

  /// Why this pin and address cannot be saved, or null.
  String? get problem {
    if (pin == null) return 'Please pin the spot on the map.';
    if (_nothingThere) {
      return 'We found no barangay at this pin. Move it to land, near a barangay.';
    }
    final a = found;
    if (a != null && !a.inService) {
      return 'This pin is in ${a.area}. We do not serve that town yet.';
    }
    if (barangayDiffers) {
      return 'The pin is in ${a!.barangay}, not in the barangay you chose. '
          'Move the pin or change the barangay.';
    }
    return null;
  }

  /// Waits for a running lookup, then gives [problem].
  Future<String?> problemBeforeSave() async {
    await _lookup;
    return problem;
  }
}

/// The map pin with city, barangay, street and (optional) landmark fields,
/// kept in step by a [PinnedAddressController]. Put it inside a [Form].
class PinnedAddressFields extends ConsumerStatefulWidget {
  const PinnedAddressFields({
    required this.controller,
    this.pinTitle = 'Pin the exact spot',
    this.pinHint = 'Drop a pin so your rider finds your exact gate.',
    this.streetLabel = 'House no., street, building',
    this.showLandmark = false,
    super.key,
  });

  final PinnedAddressController controller;
  final String pinTitle;
  final String pinHint;
  final String streetLabel;
  final bool showLandmark;

  @override
  ConsumerState<PinnedAddressFields> createState() =>
      _PinnedAddressFieldsState();
}

class _PinnedAddressFieldsState extends ConsumerState<PinnedAddressFields> {
  PinnedAddressController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    if (_c.pin != null && _c.found == null && !_c.looking) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_c.check(ref.read(pinAddressProvider)));
      });
    }
  }

  bool _finding = false;
  String? _findProblem;

  /// Looks for the typed address in our own map data and opens the map there
  /// (B365-101). It only suggests: the person moves the map and confirms.
  Future<void> _find() async {
    if (_finding) return;
    final street = _c.street.text.trim();
    final landmark = _c.landmark.text.trim();
    if (_c.barangayCode == null || (street.length < 2 && landmark.length < 2)) {
      setState(
        () => _findProblem = 'Choose the barangay and type the street first.',
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _finding = true;
      _findProblem = null;
    });
    List<PlaceHit>? hits;
    try {
      hits = await ref.read(addressFinderProvider)(
        street,
        barangayCode: _c.barangayCode,
        landmark: landmark.isEmpty ? null : landmark,
      );
    } on Object {
      // Told below. The map still works by hand.
    }
    if (!mounted) return;
    setState(() {
      _finding = false;
      if (hits == null) {
        _findProblem = 'We could not search now. Try again, or use Pin on map.';
      }
    });
    if (hits == null) return;
    if (hits.isEmpty) {
      return _pick(
        note:
            'We could not find this address on the map. Search a landmark '
            'near it, or move the map so the pin is on the gate or door.',
      );
    }
    final hit = hits.length == 1 ? hits.single : await _choose(hits);
    if (hit == null || !mounted) return;
    await _openMap(
      hit.point,
      18,
      'The pin is on ${hit.name}. Move the map so the pin is on the exact '
      'gate or door, then tap "Use this spot".',
    );
  }

  Future<PlaceHit?> _choose(List<PlaceHit> hits) =>
      showModalBottomSheet<PlaceHit>(
        context: context,
        backgroundColor: Colors.white,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (sheet) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheet).height * 0.7,
            ),
            child: ListView(
              key: const Key('address-choices'),
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                Text(
                  'Which one is nearest to you?',
                  style: bText(16, weight: FontWeight.w900),
                ),
                const SizedBox(height: 4),
                Text(
                  'You check the exact spot on the map next.',
                  style: bText(12, color: BColors.s500),
                ),
                for (final h in hits)
                  ListTile(
                    key: Key('address-choice-${h.id}'),
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.place_outlined,
                      color: BColors.green,
                    ),
                    title: Text(h.name),
                    subtitle: h.subtitle == null ? null : Text(h.subtitle!),
                    onTap: () => Navigator.pop(sheet, h),
                  ),
                Text(
                  'Place data © OpenStreetMap contributors and Byahe365 users',
                  style: bText(10, color: BColors.s500),
                ),
              ],
            ),
          ),
        ),
      );

  /// Opens the map at the pin or, when the pin does not go with the chosen
  /// barangay (or there is no pin yet), at that barangay.
  Future<void> _pick({String? note}) async {
    var start = _c.pin;
    double? zoom;
    final barangay = _c.barangayCode;
    if (barangay != null && (start == null || _c.barangayDiffers)) {
      final center = await ref.read(barangayCenterProvider)(barangay);
      if (center != null) {
        start = center;
        zoom = 15;
      }
    }
    if (!mounted) return;
    await _openMap(start, zoom, note);
  }

  Future<void> _openMap(LatLng? start, double? zoom, String? note) async {
    final at = await pickPinOnMap(
      context,
      ref,
      initial: start,
      initialZoom: zoom,
      startNote: note,
      title: widget.pinTitle,
    );
    if (at != null && mounted) {
      await _c.setPin(at, ref.read(pinAddressProvider));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _c,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._pinPart(),
        const SizedBox(height: BSpace.lg),
        ..._fields(),
      ],
    ),
  );

  List<Widget> _pinPart() {
    final a = _c.found;
    final pin = _c.pin;
    final problem = pin == null ? null : _c.problem;
    return [
      Row(
        children: [
          const Expanded(child: Eyebrow('Map pin')),
          Tag(
            pin == null ? 'Required' : 'Pinned',
            background: pin == null ? BColors.cream : BColors.okBg,
            foreground: pin == null ? BColors.orangeText : BColors.okText,
            size: 10,
          ),
        ],
      ),
      const SizedBox(height: BSpace.sm),
      if (pin == null)
        Text(
          '${widget.pinHint} We fill in the address from the pin. Or type the '
          'address below and tap Find this address.',
          style: bText(12, color: BColors.s500),
        )
      else ...[
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: PinPreview(
            key: ValueKey('${pin.latitude},${pin.longitude}'),
            point: pin,
          ),
        ),
        const SizedBox(height: BSpace.sm),
        Text(
          _c.looking
              ? 'Finding the address…'
              : a != null
              ? 'Pin is at ${a.oneLine}'
              : problem ??
                    'We could not check the address of this pin. Please fill '
                        'in the address below.',
          key: const Key('pinned-address'),
          style: bText(12, weight: FontWeight.w700, color: BColors.s600),
        ),
        if (problem != null && a != null)
          Padding(
            padding: const EdgeInsets.only(top: BSpace.sm),
            child: Column(
              key: const Key('pin-mismatch'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  problem,
                  style: bText(
                    12,
                    weight: FontWeight.w700,
                    color: BColors.danger,
                    height: 1.4,
                  ),
                ),
                if (_c.barangayDiffers)
                  TextButton(
                    key: const Key('use-pin-barangay'),
                    onPressed: _c.useBarangayOfPin,
                    child: Text('Use ${a.barangay}'),
                  ),
              ],
            ),
          ),
      ],
      const SizedBox(height: BSpace.md),
      OutlinedButton.icon(
        key: const Key('pick-pin'),
        icon: const FaIcon(FA.locationDot, size: 15),
        label: Text(pin == null ? 'Pin on map' : 'Move the pin'),
        onPressed: () => unawaited(_pick()),
      ),
    ];
  }

  List<Widget> _fields() {
    final cities = ref.watch(serviceCitiesProvider);
    final cityCode = _c.cityCode;
    final barangays = cityCode == null
        ? null
        : ref.watch(barangaysProvider(cityCode));
    final cityList = cities.value ?? const <Place>[];
    final barangayList = barangays?.value ?? const <Place>[];
    String? listed(String? code, List<Place> places) =>
        places.any((p) => p.code == code) ? code : null;
    final a = _c.found;
    return [
      DropdownButtonFormField<String>(
        // The key changes when the pin sets the value or the list arrives.
        key: ValueKey('city-$cityCode-${cityList.length}'),
        initialValue: listed(cityCode, cityList),
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'City / town'),
        items: [
          for (final c in cityList)
            DropdownMenuItem(value: c.code, child: Text(c.name)),
        ],
        onChanged: _c.chooseCity,
        validator: (v) => v == null ? 'Choose your city or town.' : null,
      ),
      if (cities.hasError || (barangays?.hasError ?? false))
        Padding(
          padding: const EdgeInsets.only(top: BSpace.sm),
          child: Text(
            'Could not load places. Check your connection.',
            style: bText(12, color: BColors.danger),
          ),
        ),
      const SizedBox(height: BSpace.md),
      DropdownButtonFormField<String>(
        key: ValueKey(
          'barangay-$cityCode-${_c.barangayCode}-${barangayList.length}',
        ),
        initialValue: listed(_c.barangayCode, barangayList),
        isExpanded: true,
        menuMaxHeight: 400,
        decoration: const InputDecoration(labelText: 'Barangay'),
        items: [
          for (final b in barangayList)
            DropdownMenuItem(value: b.code, child: Text(b.name)),
        ],
        onChanged: _c.chooseBarangay,
        validator: (v) => v == null ? 'Choose your barangay.' : null,
      ),
      const SizedBox(height: BSpace.md),
      TextFormField(
        key: const Key('address-street'),
        controller: _c.street,
        // The error goes away when the pin fills the field.
        autovalidateMode: AutovalidateMode.onUserInteractionIfError,
        textCapitalization: TextCapitalization.words,
        maxLength: 160,
        decoration: InputDecoration(
          labelText: widget.streetLabel,
          counterText: '',
        ),
        validator: (v) => (v ?? '').trim().length < 3
            ? 'Enter the house number and street.'
            : null,
      ),
      if (a != null && a.streetDiffers(_c.street.text))
        StreetHint(address: a, onUse: _c.useStreetOfPin)
      else if (a?.streetLine != null &&
          a!.houseNumber == null &&
          _c.street.text.trim() == a.streetLine)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'Please add your house or unit number.',
            key: const Key('add-house-number'),
            style: bText(12, color: BColors.orangeText),
          ),
        ),
      if (widget.showLandmark) ...[
        const SizedBox(height: BSpace.md),
        TextFormField(
          controller: _c.landmark,
          maxLength: 160,
          decoration: const InputDecoration(
            labelText: 'Landmark (optional)',
            hintText: 'Near the blue gate, beside the sari-sari store',
            counterText: '',
          ),
        ),
      ],
      if (_c.pin == null || _c.barangayDiffers) ...[
        const SizedBox(height: BSpace.md),
        OutlinedButton.icon(
          key: const Key('find-address'),
          icon: _finding
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const FaIcon(FA.magnifyingGlass, size: 15),
          label: Text(_finding ? 'Looking…' : 'Find this address on the map'),
          onPressed: _finding ? null : () => unawaited(_find()),
        ),
        if (_findProblem case final problem?)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              problem,
              key: const Key('find-address-problem'),
              style: bText(12, color: BColors.danger),
            ),
          ),
      ],
    ];
  }
}

/// "The pin is on X" under a street field that names another street. A hint
/// only: local street names are not always on the map.
class StreetHint extends StatelessWidget {
  const StreetHint({required this.address, required this.onUse, super.key});

  final PinAddress address;
  final VoidCallback onUse;

  @override
  Widget build(BuildContext context) => Padding(
    key: const Key('street-differs'),
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            'The pin is on ${address.street}. Please check the street.',
            style: bText(12, color: BColors.orangeText),
          ),
        ),
        TextButton(
          key: const Key('use-pin-street'),
          onPressed: onUse,
          child: const Text('Use it'),
        ),
      ],
    ),
  );
}
