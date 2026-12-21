import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app_widgets.dart';
import 'backend_client.dart';

class ShoppingPage extends StatefulWidget {
  const ShoppingPage({
    required this.client,
    required this.dataRevision,
    required this.onDataChanged,
    super.key,
  });

  final BackendClient client;
  final ValueListenable<int> dataRevision;
  final VoidCallback onDataChanged;

  @override
  State<ShoppingPage> createState() => _ShoppingPageState();
}

class _ShoppingPageState extends State<ShoppingPage> {
  late Future<List<Map<String, dynamic>>> _items;
  String _filter = 'Needed';
  static const _categories = [
    'Groceries',
    'Household',
    'Personal care',
    'Other',
  ];

  @override
  void initState() {
    super.initState();
    _items = widget.client.list('shopping_items');
    widget.dataRevision.addListener(_onDataChanged);
  }

  @override
  void didUpdateWidget(covariant ShoppingPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dataRevision != widget.dataRevision) {
      oldWidget.dataRevision.removeListener(_onDataChanged);
      widget.dataRevision.addListener(_onDataChanged);
      _refresh();
    }
  }

  @override
  void dispose() {
    widget.dataRevision.removeListener(_onDataChanged);
    super.dispose();
  }

  void _onDataChanged() => _refresh();
  void _refresh() {
    final items = widget.client.list('shopping_items');
    setState(() {
      _items = items;
    });
  }

  Future<void> _editItem([Map<String, dynamic>? item]) async {
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _ShoppingDialog(item: item, categories: _categories),
    );
    if (values == null) return;
    try {
      if (item == null) {
        await widget.client.create('shopping_items', values);
      } else {
        await widget.client.update('shopping_items', '${item['id']}', values);
      }
      widget.onDataChanged();
      if (mounted) {
        showAppMessage(context, item == null ? 'Item added.' : 'Item updated.');
      }
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _toggle(Map<String, dynamic> item, bool purchased) async {
    try {
      await widget.client.update('shopping_items', '${item['id']}', {
        'status': purchased ? 'bought' : 'needed',
      });
      widget.onDataChanged();
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _delete(Map<String, dynamic> item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove item?'),
        content: Text('“${item['title']}” will be removed from your list.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.client.delete('shopping_items', '${item['id']}');
      widget.onDataChanged();
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _items,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return LoadFailure(
            message: snapshot.error.toString(),
            onRetry: _refresh,
          );
        }
        if (!snapshot.hasData) return const PageLoadingState();
        final all = snapshot.data!;
        final needed = all.where((item) => item['status'] != 'bought').length;
        final bought = all.length - needed;
        final visible =
            all.where((item) {
              if (_filter == 'Needed') return item['status'] != 'bought';
              if (_filter == 'Bought') return item['status'] == 'bought';
              return true;
            }).toList()..sort((a, b) {
              final statusOrder = '${a['status']}'.compareTo('${b['status']}');
              return statusOrder != 0
                  ? statusOrder
                  : '${a['title']}'.toLowerCase().compareTo(
                      '${b['title']}'.toLowerCase(),
                    );
            });

        return PageBody(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: 'Shopping list',
                subtitle: 'Keep the things you need here.',
                action: FilledButton.icon(
                  onPressed: () => _editItem(),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add item'),
                ),
              ),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _ShoppingMetric(
                    label: 'To get',
                    value: '$needed',
                    icon: Icons.shopping_cart_outlined,
                    color: appAmber,
                  ),
                  _ShoppingMetric(
                    label: 'Picked up',
                    value: '$bought',
                    icon: Icons.check_circle_outline_rounded,
                    color: appGreen,
                  ),
                  _ShoppingMetric(
                    label: 'On your list',
                    value: '${all.length}',
                    icon: Icons.list_alt_rounded,
                    color: appCyan,
                  ),
                ],
              ),
              const SizedBox(height: 22),
              Wrap(
                spacing: 8,
                children: [
                  for (final filter in ['Needed', 'All', 'Bought'])
                    ChoiceChip(
                      label: Text(filter),
                      selected: _filter == filter,
                      onSelected: (_) => setState(() => _filter = filter),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (visible.isEmpty)
                Panel(
                  child: EmptyState(
                    icon: _filter == 'Bought'
                        ? Icons.check_circle_outline_rounded
                        : Icons.shopping_basket_outlined,
                    title: _filter == 'Bought'
                        ? 'Nothing bought yet'
                        : 'Your list is clear',
                    message: _filter == 'Bought'
                        ? 'Checked-off items will show here.'
                        : 'Add groceries or household items as they come to mind.',
                  ),
                )
              else
                for (final item in visible)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Panel(
                      padding: 10,
                      child: Row(
                        children: [
                          Checkbox(
                            value: item['status'] == 'bought',
                            onChanged: (value) => _toggle(item, value ?? false),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item['title']?.toString() ?? 'Item',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    decoration: item['status'] == 'bought'
                                        ? TextDecoration.lineThrough
                                        : null,
                                    color: item['status'] == 'bought'
                                        ? appMuted
                                        : appText,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${item['quantity'] ?? '1'}  ·  ${item['category'] ?? 'Other'}${item['notes']?.toString().trim().isNotEmpty == true ? '  ·  ${item['notes']}' : ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: appMuted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          PopupMenuButton<String>(
                            tooltip: 'Item options',
                            onSelected: (value) => value == 'edit'
                                ? _editItem(item)
                                : _delete(item),
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'edit', child: Text('Edit')),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Remove'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}

class _ShoppingMetric extends StatelessWidget {
  const _ShoppingMetric({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 190,
    child: Panel(
      padding: 14,
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: appMuted, fontSize: 12),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _ShoppingDialog extends StatefulWidget {
  const _ShoppingDialog({this.item, required this.categories});
  final Map<String, dynamic>? item;
  final List<String> categories;

  @override
  State<_ShoppingDialog> createState() => _ShoppingDialogState();
}

class _ShoppingDialogState extends State<_ShoppingDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _quantity;
  late final TextEditingController _notes;
  late String _category;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(
      text: widget.item?['title']?.toString() ?? '',
    );
    _quantity = TextEditingController(
      text: widget.item?['quantity']?.toString() ?? '1',
    );
    _notes = TextEditingController(
      text: widget.item?['notes']?.toString() ?? '',
    );
    final category = widget.item?['category']?.toString();
    _category = widget.categories.contains(category)
        ? category!
        : widget.categories.first;
  }

  @override
  void dispose() {
    _title.dispose();
    _quantity.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.item == null ? 'Add shopping item' : 'Edit shopping item',
    ),
    content: SizedBox(
      width: 420,
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _title,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Item'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Enter an item name'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _quantity,
              decoration: const InputDecoration(
                labelText: 'Quantity',
                hintText: 'e.g. 2 or 1 kg',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _category,
              decoration: const InputDecoration(labelText: 'Category'),
              items: [
                for (final category in widget.categories)
                  DropdownMenuItem(value: category, child: Text(category)),
              ],
              onChanged: (value) =>
                  setState(() => _category = value ?? widget.categories.first),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notes,
              decoration: const InputDecoration(labelText: 'Note (optional)'),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (!_formKey.currentState!.validate()) return;
          Navigator.pop(context, {
            'title': _title.text.trim(),
            'quantity': _quantity.text.trim().isEmpty
                ? '1'
                : _quantity.text.trim(),
            'category': _category,
            'status': widget.item?['status']?.toString() ?? 'needed',
            'notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
          });
        },
        child: const Text('Save item'),
      ),
    ],
  );
}
