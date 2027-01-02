import 'dart:async';

import 'package:byahe_ui/src/kit.dart';
import 'package:byahe_ui/src/tokens.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// One photo of a local place for the sign-in screens and home hero.
@immutable
class LocalSpot {
  const LocalSpot({
    required this.image,
    required this.title,
    this.subtitle,
    this.focus = Alignment.center,
  });

  final ImageProvider image;
  final String title;
  final String? subtitle;

  /// Part of the photo that stays in view on a phone.
  final Alignment focus;
}

/// Bundled photos used until admins upload real local spots
/// (Homepage manager, `core.home_banners`). Captions stay generic on purpose:
/// they do not name a place the photo may not show.
const List<LocalSpot> kFallbackSpots = [
  LocalSpot(
    image: AssetImage('assets/photos/hero_beach.webp', package: kUiPackage),
    title: 'Oriental Mindoro',
    subtitle: 'Food, parcels and pasalubong',
  ),
  LocalSpot(
    image: AssetImage('assets/photos/hero_food.webp', package: kUiPackage),
    title: 'Local food',
    subtitle: 'From stores near you',
  ),
];

/// Photo of the sign-in pages until admins upload local photos. The person
/// stands on the left; the right side is calm because the web card covers it.
const List<LocalSpot> kSignInSpots = [
  LocalSpot(
    image: AssetImage('assets/photos/hero_festival.webp', package: kUiPackage),
    title: 'Festival dancers in a street with lanterns',
    focus: Alignment(-0.79, -1),
  ),
];

/// Photos of local places that fill the parent, changing every few seconds
/// when there is more than one. A light shade at the top keeps the status bar
/// readable.
class LocalSpots extends StatefulWidget {
  const LocalSpots({
    this.spots = kSignInSpots,
    this.landscape = false,
    super.key,
  });

  final List<LocalSpot> spots;

  /// Whole page of a wide screen: keeps the right side of the photo under
  /// the card.
  final bool landscape;

  @override
  State<LocalSpots> createState() => _LocalSpotsState();
}

class _LocalSpotsState extends State<LocalSpots> {
  int _i = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _restart();
  }

  @override
  void didUpdateWidget(LocalSpots old) {
    super.didUpdateWidget(old);
    if (old.spots.length != widget.spots.length) _restart();
  }

  void _restart() {
    _timer?.cancel();
    if (widget.spots.length > 1) {
      _timer = Timer.periodic(
        const Duration(milliseconds: 4500),
        (_) => setState(() => _i++),
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spots = widget.spots.isEmpty ? kSignInSpots : widget.spots;
    final cur = _i % spots.length;
    final s = spots[cur];
    return Semantics(
      label: 'Photo: ${s.title}',
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 800),
            child: SizedBox.expand(
              key: ValueKey(cur),
              child: Image(
                image: s.image,
                fit: BoxFit.cover,
                alignment: widget.landscape ? Alignment.centerRight : s.focus,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) =>
                    const ColoredBox(color: BColors.mint),
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x40000000), Color(0x00000000)],
                stops: [0, 0.25],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// White location pill on a photo.
class AreaChip extends StatelessWidget {
  const AreaChip(this.area, {super.key});

  final String area;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(BRadius.pill),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const FaIcon(FA.locationDot, size: 14, color: BColors.green),
        const SizedBox(width: BSpace.sm),
        Flexible(
          child: Text(
            area,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: bText(13, weight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}
