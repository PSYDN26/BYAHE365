part of 'admin.dart';

/// Admin → Homepage: hero photos, deals and featured food on the customer home.
/// Every change shows on the customer app right away (open it from the launcher to check).
class AdminHomepagePage extends StatelessWidget {
  const AdminHomepagePage({super.key});

  @override
  Widget build(BuildContext context) => AdminShell(
    active: 'Homepage',
    title: 'Homepage',
    child: ListenableBuilder(
      listenable: homeContent,
      builder: (context, _) => _page(
        [
          _HeroSection(),
          const SizedBox(height: 18),
          _DealsSection(),
          const SizedBox(height: 18),
          _FeaturedSection(),
        ],
        title: 'Customer Homepage',
        sub: 'Hero photos, deals and featured food on the app home. Changes go live right away.',
      ),
    ),
  );
}

Widget _card(Widget head, Widget body) => Box(
  radius: 16,
  border: BColors.s200,
  shadow: const [],
  padding: EdgeInsets.zero,
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(padding: const EdgeInsets.fromLTRB(22, 20, 22, 16), child: head),
      const Divider(height: 1, color: BColors.s100),
      Padding(padding: const EdgeInsets.all(22), child: body),
    ],
  ),
);

Widget _icon(FaIconData i, VoidCallback? onTap, {Color color = BColors.s500, String? tip}) => Tooltip(
  message: tip ?? '',
  child: InkWell(
    borderRadius: BorderRadius.circular(8),
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.all(7),
      child: fa(i, size: 12, color: onTap == null ? BColors.s300 : color),
    ),
  ),
);

Future<String?> _pickPhoto(BuildContext context, {String? current}) => showDialog<String>(
  context: context,
  builder: (c) => AlertDialog(
    backgroundColor: Colors.white,
    title: Text('Choose a photo', style: ts(18, w: w9)),
    content: SizedBox(
      width: 560,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Prototype: sample photos. The real portal uploads a JPG or PNG, at least 1200 × 700 px.', style: ts(12, color: BColors.s500)),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final p in photoLibrary)
                GestureDetector(
                  onTap: () => Navigator.pop(c, p),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Container(
                      width: 128,
                      height: 80,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: p == current ? BColors.green : BColors.s200, width: p == current ? 3 : 1),
                      ),
                      child: Image.asset(p, fit: BoxFit.cover),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
    actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel'))],
  ),
);

class _HeroSection extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final h = homeContent.heroes;
    final live = homeContent.liveHeroes.length;
    return _card(
      Row(
        children: [
          Expanded(child: _two('Hero Photos', '$live of ${h.length} shown. They rotate every 4.5 s at the top of the home page.')),
          _btn('+ Add photo', () async {
            final p = await _pickPhoto(context);
            if (p != null) homeContent.edit(() => h.add(HeroSlide(p)));
          }),
        ],
      ),
      h.isEmpty
          ? Text('No photos. The home page shows a plain green header.', style: ts(13, color: BColors.s500))
          : Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                for (var i = 0; i < h.length; i++)
                  Container(
                    width: 220,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: BColors.s200),
                    ),
                    child: Column(
                      children: [
                        GestureDetector(
                          onTap: () async {
                            final p = await _pickPhoto(context, current: h[i].photo);
                            if (p != null) homeContent.edit(() => h[i].photo = p);
                          },
                          child: Stack(
                            children: [
                              Opacity(
                                opacity: h[i].on ? 1 : 0.35,
                                child: Image.asset(h[i].photo, width: 220, height: 120, fit: BoxFit.cover),
                              ),
                              Positioned(
                                top: 8,
                                left: 8,
                                child: Chip2('#${i + 1}', bg: const Color(0xCC0F172A), fg: Colors.white, size: 10, radius: 6),
                              ),
                              if (!h[i].on)
                                const Positioned(top: 8, right: 8, child: Chip2('HIDDEN', bg: BColors.s100, fg: BColors.s600, size: 9, radius: 6)),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                          child: Row(
                            children: [
                              _icon(FA.arrowLeft, i == 0 ? null : () => homeContent.move(h, i, -1), tip: 'Move earlier'),
                              _icon(FA.arrowRight, i == h.length - 1 ? null : () => homeContent.move(h, i, 1), tip: 'Move later'),
                              _icon(FA.trashCan, () => homeContent.edit(() => h.removeAt(i)), color: BColors.danger, tip: 'Remove'),
                              const Spacer(),
                              Toggle(h[i].on, (v) => homeContent.edit(() => h[i].on = v), w: 38, h: 22),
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

class _DealsSection extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final d = homeContent.deals;
    return _card(
      Row(
        children: [
          Expanded(child: _two('Featured Deals', 'Swipe cards under the services. Tapping one opens the service it points to.')),
          _btn('+ New deal', () async {
            final n = await _editDeal(context, null);
            if (n != null) homeContent.edit(() => d.add(n));
          }),
        ],
      ),
      d.isEmpty
          ? Text('No deals. The Deals & Promos row is hidden on the home page.', style: ts(13, color: BColors.s500))
          : Column(
              children: [
                for (var i = 0; i < d.length; i++)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: i == d.length - 1 ? Colors.transparent : BColors.s100)),
                    ),
                    child: Row(
                      children: [
                        Opacity(opacity: d[i].on ? 1 : 0.4, child: _DealThumb(d[i], width: 150)),
                        const SizedBox(width: 16),
                        Expanded(child: _two(d[i].title, '${d[i].tag} · ${d[i].sub}')),
                        SizedBox(width: 110, child: Align(alignment: Alignment.centerLeft, child: _tag('Opens ${d[i].opens.label}'))),
                        _icon(FA.arrowUp, i == 0 ? null : () => homeContent.move(d, i, -1), tip: 'Move up'),
                        _icon(FA.arrowDown, i == d.length - 1 ? null : () => homeContent.move(d, i, 1), tip: 'Move down'),
                        _icon(FA.penToSquare, () async {
                          final n = await _editDeal(context, d[i]);
                          if (n != null) homeContent.edit(() => d[i] = n);
                        }, color: BColors.green, tip: 'Edit'),
                        _icon(FA.trashCan, () => homeContent.edit(() => d.removeAt(i)), color: BColors.danger, tip: 'Delete'),
                        const SizedBox(width: 8),
                        Toggle(d[i].on, (v) => homeContent.edit(() => d[i].on = v), w: 38, h: 22),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

class _DealThumb extends StatelessWidget {
  final Deal d;
  final double width;
  const _DealThumb(this.d, {this.width = 300});
  @override
  Widget build(BuildContext context) {
    final h = width * 110 / 300;
    final k = width / 300;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20 * k + 4),
      child: Container(
        width: width,
        height: h,
        decoration: BoxDecoration(gradient: LinearGradient(colors: dealColors[d.color % dealColors.length])),
        child: Stack(
          children: [
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: width * 0.45,
              child: ShaderMask(
                shaderCallback: (r) => const LinearGradient(colors: [Colors.transparent, Color(0xE6000000)]).createShader(r),
                blendMode: BlendMode.dstIn,
                child: Image.asset(d.photo, fit: BoxFit.cover),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 16 * k, vertical: 14 * k),
              child: SizedBox(
                width: width * 0.62,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(d.tag.toUpperCase(), style: ts(9 * k + 1, w: w9, color: const Color(0xB3FFFFFF), ls: k)),
                    SizedBox(height: 4 * k),
                    Text(d.title, style: ts(17 * k, w: w9, color: Colors.white, h: 1.2), maxLines: 2, overflow: TextOverflow.ellipsis),
                    if (width > 200) ...[
                      SizedBox(height: 4 * k),
                      Text(d.sub, style: ts(11 * k, color: const Color(0xBFFFFFFF)), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<Deal?> _editDeal(BuildContext context, Deal? old) {
  final tag = TextEditingController(text: old?.tag ?? 'LIMITED TIME');
  final title = TextEditingController(text: old?.title ?? '');
  final sub = TextEditingController(text: old?.sub ?? '');
  var photo = old?.photo ?? photoLibrary[3];
  var color = old?.color ?? 0;
  var opens = old?.opens ?? ShopKind.food;
  return showDialog<Deal>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) {
        final draft = Deal(tag.text, title.text.isEmpty ? 'Deal title' : title.text, sub.text, photo, color, opens, on: old?.on ?? true);
        return AlertDialog(
          backgroundColor: Colors.white,
          title: Text(old == null ? 'New deal' : 'Edit deal', style: ts(18, w: w9)),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(child: _DealThumb(draft)),
                  const SizedBox(height: 16),
                  _input('Label (small text on top)', tag, () => set(() {})),
                  _input('Title', title, () => set(() {})),
                  _input('Subtitle', sub, () => set(() {})),
                  Text('Tapping it opens', style: ts(12, w: w7, color: BColors.s700)),
                  const SizedBox(height: 6),
                  ChipRow(
                    [for (final k in ShopKind.values) k.label],
                    opens.index,
                    (i) => set(() => opens = ShopKind.values[i]),
                    padding: const EdgeInsets.only(bottom: 12),
                  ),
                  Text('Color', style: ts(12, w: w7, color: BColors.s700)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      for (var i = 0; i < dealColors.length; i++)
                        GestureDetector(
                          onTap: () => set(() => color = i),
                          child: Container(
                            width: 30,
                            height: 30,
                            margin: const EdgeInsets.only(right: 8),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(colors: dealColors[i]),
                              border: Border.all(color: i == color ? BColors.s900 : Colors.transparent, width: 2.5),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.asset(photo, width: 72, height: 44, fit: BoxFit.cover)),
                      const SizedBox(width: 10),
                      _btn('Change photo', () async {
                        final p = await _pickPhoto(c, current: photo);
                        if (p != null) set(() => photo = p);
                      }, dark: false),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
            _btn('Save', title.text.trim().isEmpty ? () => snack(c, 'Add a title') : () => Navigator.pop(c, draft)),
          ],
        );
      },
    ),
  );
}

Widget _input(String label, TextEditingController ctl, VoidCallback changed) => Padding(
  padding: const EdgeInsets.only(bottom: 12),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: ts(12, w: w7, color: BColors.s700)),
      const SizedBox(height: 6),
      TextField(
        controller: ctl,
        onChanged: (_) => changed(),
        style: ts(14),
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: BColors.s200, width: 1.5)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: BColors.green, width: 1.5)),
        ),
      ),
    ],
  ),
);

class _FeaturedSection extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final auto = homeContent.mode == FeaturedMode.auto;
    return _card(
      Row(
        children: [
          Expanded(
            child: _two(
              'Featured Food',
              auto
                  ? 'Automatic: each customer gets their own list, ranked from their orders, recommendations, distance and reviews.'
                  : 'Manual: every customer sees the same restaurants, in this order.',
            ),
          ),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: BColors.s100, borderRadius: BorderRadius.circular(12)),
            child: Row(
              children: [
                for (final m in FeaturedMode.values)
                  GestureDetector(
                    onTap: () => homeContent.edit(() => homeContent.mode = m),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: m == homeContent.mode ? Colors.white : Colors.transparent,
                        borderRadius: BorderRadius.circular(9),
                        boxShadow: m == homeContent.mode ? const [BoxShadow(color: Color(0x14000000), blurRadius: 4)] : null,
                      ),
                      child: Row(
                        children: [
                          fa(m == FeaturedMode.auto ? FA.wandMagicSparkles : FA.solidHandPointer, size: 11, color: m == homeContent.mode ? BColors.green : BColors.s400),
                          const SizedBox(width: 6),
                          Text(
                            m == FeaturedMode.auto ? 'Automatic' : 'Manual',
                            style: ts(12, w: w8, color: m == homeContent.mode ? BColors.s900 : BColors.s400),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      auto ? _AutoFeatured() : _ManualFeatured(),
    );
  }
}

class _AutoFeatured extends StatelessWidget {
  // Not const: it must rebuild when homeContent changes.
  // ignore: prefer_const_constructors_in_immutables
  _AutoFeatured();

  @override
  Widget build(BuildContext context) {
    final w = homeContent.weights;
    final list = homeContent.suggest();
    final controls = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Eyebrow('How much each signal counts'),
        const SizedBox(height: 8),
        _weight(FA.clockRotateLeft, 'Previous orders', 'Places this customer ordered from before', w.orders, (v) => w.orders = v),
        _weight(FA.solidThumbsUp, 'Recommendations', 'Share of customers who recommend the merchant', w.recommend, (v) => w.recommend = v),
        _weight(FA.locationDot, 'Distance', 'Shorter road route from the customer\'s address', w.distance, (v) => w.distance = v),
        _weight(FA.solidStar, 'Merchant reviews', 'Star rating, weighted by number of reviews', w.reviews, (v) => w.reviews = v),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(child: Text('Hide closed merchants', style: ts(13, w: w7))),
            Toggle(homeContent.hideClosed, (v) => homeContent.edit(() => homeContent.hideClosed = v), w: 38, h: 22),
          ],
        ),
        const SizedBox(height: 12),
        Text('Show on home page', style: ts(13, w: w7)),
        ChipRow(
          const ['3', '4', '6'],
          [3, 4, 6].indexOf(homeContent.count),
          (i) => homeContent.edit(() => homeContent.count = [3, 4, 6][i]),
          padding: const EdgeInsets.only(top: 8),
        ),
      ],
    );
    final preview = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(child: Eyebrow('Preview')),
            Text('Juan Dela Cruz · Brgy. Lalud', style: ts(11, w: w7, color: BColors.s500)),
          ],
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < list.length; i++) _rankRow(i, list[i], i < homeContent.count),
        const SizedBox(height: 8),
        Text(
          'Each signal is scaled 0–100 across the merchants, then mixed with the weights. '
          'Reviews pull toward 4.0 ★ when a merchant has few, so 5 ★ from 3 people does not beat 4.8 ★ from 400.',
          style: ts(11, color: BColors.s400, h: 1.5),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (c, k) => k.maxWidth > 820
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 300, child: controls),
                const SizedBox(width: 28),
                Expanded(child: preview),
              ],
            )
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [controls, const SizedBox(height: 24), preview]),
    );
  }

  Widget _weight(FaIconData icon, String label, String sub, double v, void Function(double) set) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            fa(icon, size: 11, color: BColors.green),
            const SizedBox(width: 8),
            Expanded(child: Text(label, style: ts(13, w: w8))),
            Text('${(v * 100).round()}%', style: ts(12, w: w8, color: BColors.green)),
          ],
        ),
        Text(sub, style: ts(11, color: BColors.s400)),
        SliderTheme(
          data: const SliderThemeData(trackHeight: 4, overlayShape: RoundSliderOverlayShape(overlayRadius: 14)),
          child: Slider(
            value: v,
            onChanged: (x) => homeContent.edit(() => set((x * 20).round() / 20)),
            activeColor: BColors.green,
            inactiveColor: BColors.s200,
          ),
        ),
      ],
    ),
  );

  Widget _rankRow(int i, Suggestion s, bool shown) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: shown ? BColors.green.withValues(alpha: 0.04) : Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: shown ? BColors.green.withValues(alpha: 0.35) : BColors.s200),
    ),
    child: Row(
      children: [
        SizedBox(width: 26, child: Text('${i + 1}', style: ts(14, w: w9, color: shown ? BColors.green : BColors.s400))),
        Expanded(
          flex: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(child: Text(s.r.name, style: ts(13, w: w8), overflow: TextOverflow.ellipsis)),
                  if (!s.r.open) ...[const SizedBox(width: 6), const Chip2('CLOSED', bg: BColors.s100, fg: BColors.s500, size: 9, radius: 5)],
                ],
              ),
              Text(s.reasons.take(2).join(' · '), style: ts(11, color: BColors.orangeText), overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
        Expanded(
          flex: 3,
          child: Row(
            children: [
              _bar('Orders', s.nOrders),
              _bar('Recom.', s.nRecommend),
              _bar('Near', s.nDistance),
              _bar('Reviews', s.nReviews),
            ],
          ),
        ),
        SizedBox(
          width: 64,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('${(s.score * 100).round()}', style: ts(16, w: w9, color: shown ? BColors.green : BColors.s700)),
              Text(shown ? 'shown' : 'score', style: ts(10, color: BColors.s400)),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _bar(String l, double v) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(value: v, minHeight: 5, color: BColors.green, backgroundColor: BColors.s100),
          ),
          const SizedBox(height: 3),
          Text(l, style: ts(9, color: BColors.s400)),
        ],
      ),
    ),
  );
}

class _ManualFeatured extends StatelessWidget {
  // ignore: prefer_const_constructors_in_immutables
  _ManualFeatured();

  @override
  Widget build(BuildContext context) {
    final picked = homeContent.manual;
    final food = shopsOf(ShopKind.food);
    final ordered = [
      for (final id in picked) ...food.where((r) => r.id == id),
      ...food.where((r) => !picked.contains(r.id)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${picked.length} picked. Tick a restaurant to feature it, use the arrows to set the order.', style: ts(12, color: BColors.s500)),
        const SizedBox(height: 12),
        for (final r in ordered)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: picked.contains(r.id) ? BColors.green.withValues(alpha: 0.04) : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: picked.contains(r.id) ? BColors.green.withValues(alpha: 0.35) : BColors.s200),
            ),
            child: Row(
              children: [
                Checkbox(
                  value: picked.contains(r.id),
                  activeColor: BColors.green,
                  onChanged: (v) => homeContent.edit(() => v == true ? picked.add(r.id) : picked.remove(r.id)),
                ),
                SizedBox(
                  width: 26,
                  child: picked.contains(r.id) ? Text('${picked.indexOf(r.id) + 1}', style: ts(14, w: w9, color: BColors.green)) : null,
                ),
                Expanded(child: _two(r.name, '${r.cuisine} · ${r.rating} ★ · ${r.reviews} reviews${r.open ? '' : ' · closed'}')),
                if (picked.contains(r.id)) ...[
                  _icon(FA.arrowUp, picked.indexOf(r.id) == 0 ? null : () => homeContent.move(picked, picked.indexOf(r.id), -1), tip: 'Move up'),
                  _icon(
                    FA.arrowDown,
                    picked.indexOf(r.id) == picked.length - 1 ? null : () => homeContent.move(picked, picked.indexOf(r.id), 1),
                    tip: 'Move down',
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
