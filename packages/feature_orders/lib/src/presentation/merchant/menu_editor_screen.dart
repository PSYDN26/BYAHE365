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

class MenuEditor extends ConsumerWidget {
  const MenuEditor({required this.store, super.key});

  final Store store;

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
  Widget build(BuildContext context, WidgetRef ref) {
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
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Categories',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
              TextButton.icon(
                onPressed: () async {
                  final name = await _askName(context, 'New category');
                  if (name == null || name.isEmpty || !context.mounted) return;
                  await _guard(
                    context,
                    ref,
                    () => repo.addCategory(store.id, name, m.categories.length),
                  );
                },
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add category'),
              ),
            ],
          ),
          Wrap(
            spacing: BSpace.sm,
            runSpacing: BSpace.sm,
            children: [
              for (final c in m.categories)
                InputChip(
                  label: Text(c.name),
                  onPressed: () async {
                    final name = await _askName(
                      context,
                      'Rename category',
                      c.name,
                    );
                    if (name == null || name.isEmpty || !context.mounted) {
                      return;
                    }
                    await _guard(
                      context,
                      ref,
                      () => repo.renameCategory(c.id, name),
                    );
                  },
                  onDeleted: () => unawaited(
                    _guard(context, ref, () => repo.deleteCategory(c.id)),
                  ),
                ),
            ],
          ),
          const Divider(height: BSpace.xl),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Items',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
              FilledButton.icon(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => ItemDialog(store: store, menu: m),
                ),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add item'),
              ),
            ],
          ),
          if (m.items.isEmpty)
            const Padding(
              padding: EdgeInsets.all(BSpace.xl),
              child: Text('No items yet.', textAlign: TextAlign.center),
            ),
          for (final (title, items) in m.sections) ...[
            Padding(
              padding: const EdgeInsets.only(top: BSpace.md),
              child: Text(
                title,
                style: const TextStyle(color: BColors.muted),
              ),
            ),
            for (final i in items)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Photo(i.photoUrl, size: 48),
                title: Text(i.name),
                subtitle: Text(i.price.format()),
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (_) => ItemDialog(store: store, menu: m, item: i),
                ),
                trailing: Switch(
                  value: i.isAvailable,
                  onChanged: (v) => unawaited(
                    _guard(
                      context,
                      ref,
                      () => repo.setItemAvailable(i.id, available: v),
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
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
                      final p = await pickWebp(PhotoUse.item);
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
