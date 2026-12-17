import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app_widgets.dart';
import 'backend_client.dart';

class ExpensesPage extends StatefulWidget {
  const ExpensesPage({
    required this.client,
    required this.dataRevision,
    required this.onDataChanged,
    super.key,
  });

  final BackendClient client;
  final ValueListenable<int> dataRevision;
  final VoidCallback onDataChanged;

  @override
  State<ExpensesPage> createState() => _ExpensesPageState();
}

class _ExpensesPageState extends State<ExpensesPage> {
  late Future<List<Map<String, dynamic>>> _expenses;
  late DateTime _month;
  static const _categories = [
    'Food & dining',
    'Groceries',
    'Transport',
    'Bills',
    'Shopping',
    'Health',
    'Education',
    'Entertainment',
    'Other',
  ];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
    _expenses = widget.client.list('expenses');
    widget.dataRevision.addListener(_onDataChanged);
  }

  @override
  void didUpdateWidget(covariant ExpensesPage oldWidget) {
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
    final expenses = widget.client.list('expenses');
    setState(() {
      _expenses = expenses;
    });
  }

  Future<void> _editExpense([Map<String, dynamic>? expense]) async {
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _ExpenseDialog(expense: expense, categories: _categories),
    );
    if (values == null) return;
    try {
      if (expense == null) {
        await widget.client.create('expenses', values);
      } else {
        await widget.client.update('expenses', '${expense['id']}', values);
      }
      widget.onDataChanged();
      if (mounted) {
        showAppMessage(
          context,
          expense == null ? 'Expense saved.' : 'Expense updated.',
        );
      }
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  Future<void> _deleteExpense(Map<String, dynamic> expense) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete expense?'),
        content: Text(
          '“${expense['title']}” will be removed from your records.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.client.delete('expenses', '${expense['id']}');
      widget.onDataChanged();
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _expenses,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return LoadFailure(
            message: snapshot.error.toString(),
            onRetry: _refresh,
          );
        }
        if (!snapshot.hasData) return const PageLoadingState();

        final all = snapshot.data!;
        final now = DateTime.now();
        final daysForAverage =
            _month.year == now.year && _month.month == now.month
            ? now.day
            : DateTime(_month.year, _month.month + 1, 0).day;
        final monthEntries = all.where((entry) {
          final date = DateTime.tryParse('${entry['spent_at'] ?? ''}')
              ?.toLocal();
          return date != null &&
              date.year == _month.year &&
              date.month == _month.month;
        }).toList()..sort((a, b) => _expenseDate(b).compareTo(_expenseDate(a)));
        final total = monthEntries.fold<double>(
          0,
          (sum, entry) => sum + _amount(entry),
        );
        final categories = <String, double>{};
        for (final entry in monthEntries) {
          final category = entry['category']?.toString() ?? 'Other';
          categories[category] = (categories[category] ?? 0) + _amount(entry);
        }
        final topCategory = categories.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));

        return PageBody(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: 'Expenses',
                subtitle: 'Keep track of what you spend each month.',
                action: FilledButton.icon(
                  onPressed: () => _editExpense(),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add expense'),
                ),
              ),
              Panel(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 650;
                    final content = Row(
                      children: [
                        IconButton.filledTonal(
                          tooltip: 'Previous month',
                          onPressed: () => setState(
                            () => _month = DateTime(
                              _month.year,
                              _month.month - 1,
                            ),
                          ),
                          icon: const Icon(Icons.chevron_left_rounded),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${_monthNames[_month.month - 1]} ${_month.year}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        IconButton.filledTonal(
                          tooltip: 'Next month',
                          onPressed: () => setState(
                            () => _month = DateTime(
                              _month.year,
                              _month.month + 1,
                            ),
                          ),
                          icon: const Icon(Icons.chevron_right_rounded),
                        ),
                        if (!compact) const SizedBox(width: 18),
                        if (!compact)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              const Text(
                                'TOTAL THIS MONTH',
                                style: TextStyle(
                                  color: appMuted,
                                  fontSize: 10,
                                  letterSpacing: 1,
                                ),
                              ),
                              Text(
                                _formatMoney(total),
                                style: Theme.of(context).textTheme.headlineSmall
                                    ?.copyWith(color: appGreen),
                              ),
                            ],
                          ),
                      ],
                    );
                    if (compact) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          content,
                          const SizedBox(height: 12),
                          Text(
                            'Total this month  ·  ${_formatMoney(total)}',
                            style: const TextStyle(
                              color: appGreen,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      );
                    }
                    return content;
                  },
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _ExpenseMetric(
                    label: 'Entries',
                    value: '${monthEntries.length}',
                    icon: Icons.receipt_long_outlined,
                    color: appCyan,
                  ),
                  _ExpenseMetric(
                    label: 'Average per day',
                    value: _formatMoney(total / daysForAverage),
                    icon: Icons.today_outlined,
                    color: appAmber,
                  ),
                  _ExpenseMetric(
                    label: 'Top category',
                    value: topCategory.isEmpty ? '—' : topCategory.first.key,
                    icon: Icons.pie_chart_outline_rounded,
                    color: appRose,
                  ),
                ],
              ),
              const SizedBox(height: 24),
              SectionHeader(
                title: 'Expenses this month',
                subtitle:
                    '${monthEntries.length} entries in ${_monthNames[_month.month - 1]}',
              ),
              if (monthEntries.isEmpty)
                const Panel(
                  child: EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'No expenses yet',
                    message: 'Nothing here yet. Add an expense to get started.',
                  ),
                )
              else
                for (final entry in monthEntries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Panel(
                      padding: 12,
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: appPurple.withValues(alpha: .13),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              _categoryIcon(
                                entry['category']?.toString() ?? '',
                              ),
                              color: appPurple,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  entry['title']?.toString() ?? 'Expense',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${entry['category'] ?? 'Other'}  ·  ${formatDate(entry['spent_at'])}',
                                  style: const TextStyle(
                                    color: appMuted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            _formatMoney(_amount(entry)),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: appText,
                            ),
                          ),
                          PopupMenuButton<String>(
                            tooltip: 'Expense options',
                            onSelected: (value) => value == 'edit'
                                ? _editExpense(entry)
                                : _deleteExpense(entry),
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'edit', child: Text('Edit')),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Delete'),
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

class _ExpenseMetric extends StatelessWidget {
  const _ExpenseMetric({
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
    width: 220,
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
                  style: const TextStyle(color: appMuted, fontSize: 12),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _ExpenseDialog extends StatefulWidget {
  const _ExpenseDialog({this.expense, required this.categories});
  final Map<String, dynamic>? expense;
  final List<String> categories;

  @override
  State<_ExpenseDialog> createState() => _ExpenseDialogState();
}

class _ExpenseDialogState extends State<_ExpenseDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _amount;
  late final TextEditingController _notes;
  late DateTime _date;
  late String _category;

  @override
  void initState() {
    super.initState();
    final expense = widget.expense;
    _title = TextEditingController(text: expense?['title']?.toString() ?? '');
    _amount = TextEditingController(text: expense?['amount']?.toString() ?? '');
    _notes = TextEditingController(text: expense?['notes']?.toString() ?? '');
    _date =
        DateTime.tryParse('${expense?['spent_at'] ?? ''}')?.toLocal() ??
        DateTime.now();
    final existing = expense?['category']?.toString();
    _category = widget.categories.contains(existing)
        ? existing!
        : widget.categories.last;
  }

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  String? _validateAmount(String? value) {
    final amount = double.tryParse((value ?? '').trim().replaceAll(',', ''));
    return amount == null || !amount.isFinite || amount <= 0
        ? 'Enter an amount greater than zero'
        : null;
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.expense == null ? 'Add expense' : 'Edit expense'),
    content: SizedBox(
      width: 440,
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _title,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'What did you spend on?',
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter a description'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Amount',
                  prefixText: '₹ ',
                ),
                validator: _validateAmount,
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
                    setState(() => _category = value ?? widget.categories.last),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final date = await AppPickers.pickDate(
                      context,
                      initialDate: _date,
                    );
                    if (date != null) setState(() => _date = date);
                  },
                  icon: const Icon(Icons.calendar_today_outlined, size: 16),
                  label: Text(
                    'Date  ·  ${formatDate(_date.toIso8601String())}',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notes,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                ),
              ),
            ],
          ),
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
          final spentAt = DateTime(
            _date.year,
            _date.month,
            _date.day,
            12,
          ).toIso8601String();
          Navigator.pop(context, {
            'title': _title.text.trim(),
            'amount': double.parse(_amount.text.trim().replaceAll(',', '')),
            'currency': 'INR',
            'category': _category,
            'spent_at': spentAt,
            'notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
          });
        },
        child: const Text('Save expense'),
      ),
    ],
  );
}

double _amount(Map<String, dynamic> expense) =>
    (expense['amount'] as num?)?.toDouble() ??
    double.tryParse('${expense['amount']}') ??
    0;
DateTime _expenseDate(Map<String, dynamic> expense) =>
    DateTime.tryParse('${expense['spent_at'] ?? ''}') ?? DateTime(1970);

String _formatMoney(double amount) {
  final fixed = amount.toStringAsFixed(2).split('.');
  final whole = fixed.first.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '₹$whole.${fixed.last}';
}

IconData _categoryIcon(String category) => switch (category.toLowerCase()) {
  'food & dining' || 'groceries' => Icons.restaurant_outlined,
  'transport' => Icons.directions_car_outlined,
  'bills' => Icons.receipt_outlined,
  'shopping' => Icons.shopping_bag_outlined,
  'health' => Icons.favorite_outline_rounded,
  'education' => Icons.school_outlined,
  'entertainment' => Icons.movie_outlined,
  _ => Icons.payments_outlined,
};

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
