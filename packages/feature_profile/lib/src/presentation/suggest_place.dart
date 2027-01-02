import 'dart:typed_data';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_maps/byahe_maps.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/src/data/place_search.dart';
import 'package:feature_profile/src/media/webp_photo.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

typedef PlacePhotoPicker =
    Future<({Uint8List bytes, String mimeType})?> Function();

Future<({Uint8List bytes, String mimeType})?> _defaultPick() async {
  final p = await pickWebp(PhotoUse.item, source: PhotoSource.camera);
  return p == null ? null : (bytes: p.bytes, mimeType: p.mimeType);
}

/// For the pin picker: open the suggestion form at [at].
Future<void> openSuggestPlace(BuildContext context, LatLng at) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => SuggestPlaceScreen(at: at)),
    );

/// For the pin picker: report a wrong or closed place.
Future<void> openReportPlace(BuildContext context, PlaceHit hit) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => ReportPlaceSheet(hit: hit),
    );

/// "Suggest a place" (ENH-004). Private until Byahe365 staff approve it.
class SuggestPlaceScreen extends ConsumerStatefulWidget {
  const SuggestPlaceScreen({
    required this.at,
    this.locationSource = const DeviceLocationSource(),
    this.pickPhoto = _defaultPick,
    super.key,
  });

  final LatLng at;
  final LocationSource locationSource;
  final PlacePhotoPicker pickPhoto;

  @override
  ConsumerState<SuggestPlaceScreen> createState() => _SuggestPlaceScreenState();
}

class _SuggestPlaceScreenState extends ConsumerState<SuggestPlaceScreen> {
  final _name = TextEditingController();
  final _landmark = TextEditingController();
  String? _category;
  ({Uint8List bytes, String mimeType})? _photo;
  String? _error;
  bool _sent = false;

  @override
  void dispose() {
    _name.dispose();
    _landmark.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final p = await pickOrTell(context, widget.pickPhoto);
    if (p != null && mounted) setState(() => _photo = p);
  }

  Future<void> _send() async {
    final name = _name.text.trim();
    if (name.length < 2) {
      setState(() => _error = 'Please type the place name.');
      return;
    }
    if (_category == null) {
      setState(() => _error = 'Please pick a type of place.');
      return;
    }
    setState(() => _error = null);
    // Phone GPS helps staff trust the pin. Optional: no GPS still works.
    LatLng? gps;
    final fix = await widget.locationSource.current();
    if (fix case LocationFix(:final point)) gps = point;
    try {
      await ref
          .read(placeSuggestionRepositoryProvider)
          .suggest(
            name: name,
            category: _category!,
            at: widget.at,
            landmark: _landmark.text.trim().isEmpty ? null : _landmark.text,
            photo: _photo,
            gps: gps,
          );
      if (mounted) setState(() => _sent = true);
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Suggest a place')),
    body: _sent
        ? Padding(
            key: const Key('suggest-sent'),
            padding: const EdgeInsets.all(BSpace.xl),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  size: 56,
                  color: BColors.green,
                ),
                const SizedBox(height: BSpace.md),
                Text(
                  'Thank you! Our team will check it. It shows in search once '
                  'approved.',
                  textAlign: TextAlign.center,
                  style: bText(14),
                ),
                const SizedBox(height: BSpace.lg),
                ActionButton(
                  label: 'Done',
                  onPressed: () async => Navigator.of(context).pop(),
                ),
              ],
            ),
          )
        : ListView(
            padding: const EdgeInsets.all(BSpace.lg),
            children: [
              PinPreview(point: widget.at),
              const SizedBox(height: BSpace.md),
              Text(
                'Only public places, like stores, landmarks and offices. Do '
                'not add homes, phone numbers or house numbers.',
                style: bText(12, color: BColors.s500),
              ),
              const SizedBox(height: BSpace.md),
              FieldLabel(
                'Place name',
                child: TextField(
                  key: const Key('suggest-name'),
                  controller: _name,
                  maxLength: 80,
                  textCapitalization: TextCapitalization.words,
                ),
              ),
              FieldLabel(
                'Type of place',
                child: DropdownButtonFormField<String>(
                  key: const Key('suggest-category'),
                  initialValue: _category,
                  items: [
                    for (final e in placeCategories.entries)
                      DropdownMenuItem(value: e.key, child: Text(e.value)),
                  ],
                  onChanged: (v) => setState(() => _category = v),
                ),
              ),
              FieldLabel(
                'Landmark note (optional)',
                child: TextField(
                  key: const Key('suggest-landmark'),
                  controller: _landmark,
                  maxLength: 200,
                  decoration: const InputDecoration(
                    hintText: 'For example: beside the chapel',
                  ),
                ),
              ),
              OutlinedButton.icon(
                key: const Key('suggest-photo'),
                onPressed: _pickPhoto,
                icon: Icon(
                  _photo == null
                      ? Icons.photo_camera_outlined
                      : Icons.check_rounded,
                ),
                label: Text(
                  _photo == null ? 'Add a photo (optional)' : 'Photo added',
                ),
              ),
              if (_error case final e?) ...[
                const SizedBox(height: BSpace.md),
                Text(
                  e,
                  key: const Key('suggest-error'),
                  style: bText(13, color: BColors.orangeText),
                ),
              ],
              const SizedBox(height: BSpace.lg),
              ActionButton(
                key: const Key('suggest-send'),
                label: 'Send suggestion',
                onPressed: _send,
              ),
            ],
          ),
  );
}

/// Report a wrong, closed or duplicate place.
class ReportPlaceSheet extends ConsumerStatefulWidget {
  const ReportPlaceSheet({required this.hit, super.key});

  final PlaceHit hit;

  @override
  ConsumerState<ReportPlaceSheet> createState() => _ReportPlaceSheetState();
}

class _ReportPlaceSheetState extends ConsumerState<ReportPlaceSheet> {
  String? _reason;
  String? _error;

  Future<void> _send() async {
    final reason = _reason;
    if (reason == null) {
      setState(() => _error = 'Please pick what is wrong.');
      return;
    }
    try {
      await ref
          .read(placeSuggestionRepositoryProvider)
          .report(widget.hit, reason);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      Navigator.of(context).pop();
      messenger?.showSnackBar(
        const SnackBar(content: Text('Thanks. Our team will check it.')),
      );
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(BSpace.lg, 0, BSpace.lg, BSpace.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'What is wrong with ${widget.hit.name}?',
            style: bText(15, weight: FontWeight.w800),
          ),
          RadioGroup<String>(
            groupValue: _reason,
            onChanged: (v) => setState(() => _reason = v),
            child: Column(
              children: [
                for (final e in placeReportReasons.entries)
                  RadioListTile<String>(
                    key: Key('report-${e.key}'),
                    contentPadding: EdgeInsets.zero,
                    value: e.key,
                    title: Text(e.value),
                  ),
              ],
            ),
          ),
          if (_error case final e?)
            Text(
              e,
              key: const Key('report-error'),
              style: bText(13, color: BColors.orangeText),
            ),
          const SizedBox(height: BSpace.sm),
          ActionButton(
            key: const Key('report-send'),
            label: 'Send report',
            onPressed: _send,
          ),
        ],
      ),
    ),
  );
}
