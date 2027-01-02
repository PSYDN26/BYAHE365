import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/src/data/order_providers.dart';
import 'package:feature_orders/src/domain/models.dart';
import 'package:feature_orders/src/domain/repositories.dart';
import 'package:feature_orders/src/presentation/widgets.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Merchant menu: categories (add, rename, delete) and items (photo, price,
/// available). Photos are uploads converted to WebP (D25).
class MenuEditorScreen extends StatelessWidget {
  const MenuEditorScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Menu')),
    body: const MyMenuView(),
  );
}

/// The signed-in merchant's menu editor (no app bar), for the web shell.
class MyMenuView extends ConsumerWidget {
  const MyMenuView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(myStoreProvider);
    return store.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: failureText(e, 'Could not load your store.'),
        onRetry: () async => ref.invalidate(myStoreProvider),
      ),
      data: (s) => s == null
          ? const EmptyView(
              icon: Icons.storefront_rounded,
              title: 'Set up your store first',
            )
          : MenuEditor(store: s),
    );
  }
}

class MenuEditor extends ConsumerStatefulWidget {
  const MenuEditor({required this.store, super.key});

  final Store store;

  @override
  ConsumerState<MenuEditor> createState() => _MenuEditorState();
}

/// Tap a category to show only its items (Sherwin, Dec 23: easier category
/// management). Tap it again, or "All", to show everything. Rename is a
/// button on the picked category; the chip's x deletes it.
class _MenuEditorState extends ConsumerState<MenuEditor> {
  String? _filter;

  Store get store => widget.store;

  Future<String?> _askName(BuildContext context, String title, [String? old]) {
    final c = TextEditingController(text: old);
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLength: 40,
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, c.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    ).whenComplete(c.dispose);
  }

  Future<void> _guard(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function() run,
  ) async {
    try {
      await run();
      ref.invalidate(menuProvider(store.id));
    } on AppFailure catch (e) {
      if (context.mounted) showFailure(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final menu = ref.watch(menuProvider(store.id));
    final repo = ref.read(storeRepositoryProvider);
    return menu.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(
        message: failureText(e, 'Could not load the menu.'),
        onRetry: () async => ref.invalidate(menuProvider(store.id)),
      ),
      data: (m) => ListView(
        padding: const EdgeInsets.all(BSpace.lg),
        children: [
          SectionCard(
            title: 'Categories',
            icon: FA.tags,
            trailing: _SmallAction(
              key: const Key('menu-add-category'),
              label: 'Add category',
              onTap: () async {
                final name = await _askName(context, 'New category');
                if (name == null || name.isEmpty || !context.mounted) return;
                await _guard(
                  context,
                  ref,
                  () => repo.addCategory(store.id, name, m.categories.length),
                );
              },
            ),
            child: m.categories.isEmpty
                ? Text(
                    'Add categories like "Rice meals" or "Drinks" first.',
                    style: bText(12, color: BColors.s500),
                  )
                : _categoryChips(context, m, repo),
          ),
          SectionCard(
            title: 'Items',
            icon: FA.utensils,
            trailing: _SmallAction(
              key: const Key('menu-add-item'),
              label: 'Add item',
              onTap: () => showDialog<void>(
                context: context,
                builder: (_) => ItemDialog(store: store, menu: m),
              ),
            ),
            child: m.items.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: BSpace.lg),
                    child: Center(
                      child: Text(
                        'No items yet. Tap Add item.',
                        style: bText(13, color: BColors.s500),
                      ),
                    ),
                  )
                : _itemList(context, m, repo),
          ),
        ],
      ),
    );
  }

  int _count(Menu m, String categoryId) =>
      m.items.where((i) => i.categoryId == categoryId).length;

  Widget _categoryChips(BuildContext context, Menu m, StoreRepository repo) {
    final picked = m.categories.where((c) => c.id == _filter).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: BSpace.sm,
          runSpacing: BSpace.sm,
          children: [
            ChoiceChip(
              key: const Key('menu-cat-all'),
              label: Text(
                'All (${m.items.length})',
                style: bText(12, weight: FontWeight.w700),
              ),
              selected: picked == null,
              onSelected: (_) => setState(() => _filter = null),
            ),
            for (final c in m.categories)
              InputChip(
                key: Key('menu-cat-${c.id}'),
                label: Text(
                  '${c.name} (${_count(m, c.id)})',
                  style: bText(12, weight: FontWeight.w700),
                ),
                selected: c.id == picked?.id,
                showCheckmark: false,
                selectedColor: BColors.mint,
                backgroundColor: BColors.s50,
                side: BorderSide(
                  color: c.id == picked?.id ? BColors.green : BColors.s200,
                ),
                tooltip: 'Show only ${c.name}',
                onPressed: () => setState(
                  () => _filter = c.id == _filter ? null : c.id,
                ),
                onDeleted: () => unawaited(
                  _guard(context, ref, () async {
                    await repo.deleteCategory(c.id);
                    if (mounted && _filter == c.id) {
                      setState(() => _filter = null);
                    }
                  }),
                ),
              ),
          ],
        ),
        if (picked != null)
          Padding(
            padding: const EdgeInsets.only(top: BSpace.sm),
            child: TextButton.icon(
              key: const Key('menu-rename-category'),
              onPressed: () async {
                final name = await _askName(
                  context,
                  'Rename category',
                  picked.name,
                );
                if (name == null || name.isEmpty || !context.mounted) return;
                await _guard(
                  context,
                  ref,
                  () => repo.renameCategory(picked.id, name),
                );
              },
              icon: const FaIcon(FA.pen, size: 12),
              label: Text(
                'Rename "${picked.name}"',
                style: bText(12, weight: FontWeight.w800, color: BColors.green),
              ),
            ),
          ),
      ],
    );
  }

  Widget _itemRow(
    BuildContext context,
    Menu m,
    StoreRepository repo,
    MenuItem i,
  ) => _ItemRow(
    item: i,
    onEdit: () => showDialog<void>(
      context: context,
      builder: (_) => ItemDialog(store: store, menu: m, item: i),
    ),
    onAvailable: (v) => unawaited(
      _guard(
        context,
        ref,
        () => repo.setItemAvailable(i.id, available: v),
      ),
    ),
  );

  Widget _itemList(BuildContext context, Menu m, StoreRepository repo) {
    final picked = m.categories.where((c) => c.id == _filter).firstOrNull;
    if (picked != null) {
      final items = m.items.where((i) => i.categoryId == picked.id).toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 4),
            child: Eyebrow('${picked.name} · ${items.length}'),
          ),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: BSpace.lg),
              child: Center(
                child: Text(
                  'No items in ${picked.name} yet.',
                  style: bText(13, color: BColors.s500),
                ),
              ),
            ),
          for (final i in items) _itemRow(context, m, repo, i),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (title, items) in m.sections) ...[
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 4),
            child: Eyebrow(title),
          ),
          for (final i in items) _itemRow(context, m, repo, i),
        ],
      ],
    );
  }
}

class _SmallAction extends StatelessWidget {
  const _SmallAction({required this.label, required this.onTap, super.key});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: onTap,
    style: TextButton.styleFrom(
      foregroundColor: BColors.green,
      visualDensity: VisualDensity.compact,
    ),
    icon: const FaIcon(FA.plus, size: 12),
    label: Text(
      label,
      style: bText(12, weight: FontWeight.w800, color: BColors.green),
    ),
  );
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.item,
    required this.onEdit,
    required this.onAvailable,
  });

  final MenuItem item;
  final VoidCallback onEdit;
  final ValueChanged<bool> onAvailable;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onEdit,
    borderRadius: BorderRadius.circular(12),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Opacity(
            opacity: item.isAvailable ? 1 : 0.5,
            child: Photo(item.photoUrl, size: 52),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  overflow: TextOverflow.ellipsis,
                  style: bText(14, weight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(
                      item.price.format(),
                      style: bText(
                        13,
                        weight: FontWeight.w800,
                        color: BColors.green,
                      ),
                    ),
                    if (!item.isAvailable) ...[
                      const SizedBox(width: 8),
                      Text(
                        'Not available',
                        style: bText(
                          11,
                          weight: FontWeight.w700,
                          color: BColors.orangeText,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Edit item',
            onPressed: onEdit,
            icon: const FaIcon(FA.penToSquare, size: 15, color: BColors.s500),
          ),
          Switch(value: item.isAvailable, onChanged: onAvailable),
        ],
      ),
    ),
  );
}

class ItemDialog extends ConsumerStatefulWidget {
  const ItemDialog({
    required this.store,
    required this.menu,
    this.item,
    super.key,
  });

  final Store store;
  final Menu menu;
  final MenuItem? item;

  @override
  ConsumerState<ItemDialog> createState() => _ItemDialogState();
}

class _ItemDialogState extends ConsumerState<ItemDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.item?.name);
  late final _desc = TextEditingController(text: widget.item?.description);
  late final _price = TextEditingController(
    text: widget.item == null
        ? ''
        : (widget.item!.price.centavos / 100).toStringAsFixed(
            widget.item!.price.centavos % 100 == 0 ? 0 : 2,
          ),
  );
  late String? _category = widget.item?.categoryId;
  late bool _available = widget.item?.isAvailable ?? true;
  late String? _photoPath = widget.item?.photoPath;
  WebpPhoto? _newPhoto;

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    _price.dispose();
    super.dispose();
  }

  static int? centavosOf(String text) {
    final v = double.tryParse(text.trim());
    if (v == null) return null;
    return (v * 100).round();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final repo = ref.read(storeRepositoryProvider);
    try {
      final photo = _newPhoto;
      if (photo != null) {
        _photoPath = await repo.uploadPhoto(
          widget.store.id,
          photo.bytes,
          contentType: photo.mimeType,
        );
        _newPhoto = null;
      }
      await repo.saveItem(
        MenuItemDraft(
          id: widget.item?.id,
          storeId: widget.store.id,
          categoryId: _category,
          name: _name.text,
          description: _desc.text,
          price: Money(centavosOf(_price.text)!),
          photoPath: _photoPath,
          isAvailable: _available,
        ),
      );
      ref.invalidate(menuProvider(widget.store.id));
      if (mounted) Navigator.pop(context);
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    }
  }

  Future<void> _delete() async {
    try {
      await ref.read(storeRepositoryProvider).deleteItem(widget.item!.id);
      ref.invalidate(menuProvider(widget.store.id));
      if (mounted) Navigator.pop(context);
    } on AppFailure catch (e) {
      if (mounted) showFailure(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.item == null ? 'Add item' : 'Edit item'),
    content: SizedBox(
      width: 420,
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  if (_newPhoto != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.memory(
                        _newPhoto!.bytes,
                        width: 72,
                        height: 72,
                        fit: BoxFit.cover,
                      ),
                    )
                  else
                    Photo(widget.item?.photoUrl, size: 72),
                  const SizedBox(width: BSpace.md),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final p = await pickOrTell(
                        context,
                        () => pickAndCrop(context, PhotoUse.item),
                      );
                      if (p != null && mounted) setState(() => _newPhoto = p);
                    },
                    icon: const Icon(Icons.photo_camera_rounded),
                    label: const Text('Photo'),
                  ),
                ],
              ),
              TextFormField(
                controller: _name,
                maxLength: 80,
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Please add a name.' : null,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              TextFormField(
                controller: _desc,
                maxLength: 300,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                ),
              ),
              TextFormField(
                controller: _price,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp('[0-9.]')),
                ],
                validator: (v) {
                  final c = centavosOf(v ?? '');
                  return c == null || c < 100
                      ? 'Price must be ₱1 or more.'
                      : null;
                },
                decoration: const InputDecoration(
                  labelText: 'Price',
                  prefixText: '₱ ',
                ),
              ),
              DropdownButtonFormField<String?>(
                initialValue: _category,
                decoration: const InputDecoration(labelText: 'Category'),
                items: [
                  const DropdownMenuItem(child: Text('None')),
                  for (final c in widget.menu.categories)
                    DropdownMenuItem(value: c.id, child: Text(c.name)),
                ],
                onChanged: (v) => setState(() => _category = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _available,
                title: const Text('Available'),
                onChanged: (v) => setState(() => _available = v),
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      if (widget.item != null)
        TextButton(
          style: TextButton.styleFrom(foregroundColor: BColors.danger),
          onPressed: _delete,
          child: const Text('Delete'),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      SizedBox(
        width: 120,
        child: ActionButton(label: 'Save', onPressed: _save),
      ),
    ],
  );
}
