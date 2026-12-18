part of 'admin.dart';

/// Admin → Store categories. Merchants pick up to 3 from these lists; customers filter by them.
class AdminCategoriesPage extends StatelessWidget {
  const AdminCategoriesPage({super.key});

  @override
  Widget build(BuildContext context) => AdminShell(
    active: 'Store categories',
    title: 'Store categories',
    child: ListenableBuilder(
      listenable: storeCategories,
      builder: (context, _) => _page(
        [
          _wrapRow([
            for (final (k, name) in [(ShopKind.food, 'Food'), (ShopKind.pasalubong, 'Pasalubong')]) _list(context, k, name),
          ], min: 380),
        ],
        title: 'Store categories',
        sub: 'Each store picks 1 to ${StoreCategories.maxPerStore} categories from these lists. Customers use them as filters in the app.',
      ),
    ),
  );

  Widget _list(BuildContext context, ShopKind k, String name) {
    final list = storeCategories.of(k);
    return Box(
      radius: 14,
      border: BColors.s200,
      shadow: const [],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('$name · ${list.length}', style: ts(15, w: w8))),
              _btn('Add', () => _edit(context, k, null)),
            ],
          ),
          const SizedBox(height: 10),
          for (final c in list)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: BColors.s100))),
              child: Row(
                children: [
                  Expanded(child: _two(c, '${storeCategories.storesUsing(k, c)} store(s)')),
                  IconButton(tooltip: 'Rename', onPressed: () => _edit(context, k, c), icon: fa(FA.pen, size: 13, color: BColors.s500)),
                  IconButton(tooltip: 'Delete', onPressed: () => _delete(context, k, c), icon: fa(FA.trashCan, size: 13, color: const Color(0xFFDC2626))),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _edit(BuildContext context, ShopKind k, String? old) async {
    final ctl = TextEditingController(text: old ?? '');
    String? err;
    await showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(old == null ? 'Add category' : 'Rename "$old"', style: ts(17, w: w8)),
          content: SizedBox(
            width: 340,
            child: TextField(
              controller: ctl,
              autofocus: true,
              decoration: InputDecoration(labelText: 'Name', errorText: err, border: const OutlineInputBorder()),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: Text('Cancel', style: ts(13, w: w7, color: BColors.s600))),
            _btn('Save', () {
              final e = old == null ? storeCategories.add(k, ctl.text) : storeCategories.rename(k, old, ctl.text);
              if (e != null) {
                set(() => err = e);
              } else {
                Navigator.pop(c);
              }
            }),
          ],
        ),
      ),
    );
  }

  Future<void> _delete(BuildContext context, ShopKind k, String c) async {
    final n = storeCategories.storesUsing(k, c);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Delete "$c"?', style: ts(17, w: w8)),
        content: Text(n == 0 ? 'No store uses it.' : '$n store(s) use it. It is taken off those stores.', style: ts(13, color: BColors.s600)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text('Cancel', style: ts(13, w: w7, color: BColors.s600))),
          _btn('Delete', () => Navigator.pop(d, true)),
        ],
      ),
    );
    if (ok == true) storeCategories.remove(k, c);
  }
}
