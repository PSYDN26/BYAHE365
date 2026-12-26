import 'dart:async';

import 'package:byahe_ui/src/kit.dart';
import 'package:byahe_ui/src/tokens.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// One photo of a local place for the sign-in screens and home hero.
@immutable
class LocalSpot {
  const LocalSpot({required this.image, required this.title, this.subtitle});

  final ImageProvider image;
  final String title;
  final String? subtitle;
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

/// Rotating photos of local places (approved teal sign-in design).
///
/// [background] fills the parent and fades to white at the bottom so text on
/// top stays readable. Otherwise it is a rounded card of [height].
class LocalSpots extends StatefulWidget {
  const LocalSpots({
    this.spots = kFallbackSpots,
    this.area = 'Oriental Mindoro',
    this.background = false,
    this.height = 300,
    this.compact = false,
    super.key,
  });

  final List<LocalSpot> spots;

  /// Text of the location chip.
  final String area;
  final bool background;
  final double height;
  final bool compact;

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
    final spots = widget.spots.isEmpty ? kFallbackSpots : widget.spots;
    final cur = _i % spots.length;
    final s = spots[cur];
    final photo = AnimatedSwitcher(
      duration: const Duration(milliseconds: 800),
      child: SizedBox.expand(
        key: ValueKey(cur),
        child: Image(
          image: s.image,
          fit: BoxFit.cover,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => const ColoredBox(color: BColors.mint),
        ),
      ),
    );
    final dots = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var k = 0; k < spots.length; k++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            margin: const EdgeInsets.only(right: 4),
            width: k == cur ? 16 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: k == cur ? BColors.orange : const Color(0xCCFFFFFF),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    );
    const shadow = [Shadow(color: Color(0x80000000), blurRadius: 8)];
    final caption = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _AreaChip(widget.area),
        const SizedBox(height: 10),
        Text(
          s.title,
          style: bText(
            widget.compact ? 15 : 22,
            weight: FontWeight.w800,
            color: Colors.white,
          ).copyWith(shadows: shadow),
        ),
        if (s.subtitle != null && !widget.compact)
          Text(
            s.subtitle!,
            style: bText(
              12,
              weight: FontWeight.w600,
              color: Colors.white,
            ).copyWith(shadows: shadow),
          ),
        const SizedBox(height: BSpace.sm),
        if (spots.length > 1) dots,
      ],
    );

    if (widget.background) {
      return Semantics(
        label: 'Photo: ${s.title}',
        child: Stack(
          fit: StackFit.expand,
          children: [
            photo,
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x66000000), Color(0x00000000)],
                  stops: [0, 0.4],
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 72, 0),
                child: Align(alignment: Alignment.topLeft, child: caption),
              ),
            ),
          ],
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: SizedBox(
        height: widget.height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            photo,
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x00000000),
                    Color(0x00000000),
                    Color(0x99000000),
                  ],
                  stops: [0, 0.45, 1],
                ),
              ),
            ),
            Positioned(left: 16, right: 16, bottom: 12, child: caption),
          ],
        ),
      ),
    );
  }
}

class _AreaChip extends StatelessWidget {
  const _AreaChip(this.area);

  final String area;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(BRadius.pill),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const FaIcon(FA.locationDot, size: 10, color: BColors.green),
        const SizedBox(width: 5),
        Text(
          area,
          style: bText(11, weight: FontWeight.w700, color: BColors.greenDark),
        ),
      ],
    ),
  );
}

/// White panel with a soft fade on its top edge, so a form over a photo
/// always sits on solid white.
class WhitePanel extends StatelessWidget {
  const WhitePanel({required this.child, this.feather = 64, super.key});

  final Widget child;
  final double feather;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        height: feather,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x00FFFFFF), Color(0xB3FFFFFF), Colors.white],
            stops: [0, 0.55, 1],
          ),
        ),
      ),
      ColoredBox(color: Colors.white, child: child),
    ],
  );
}
