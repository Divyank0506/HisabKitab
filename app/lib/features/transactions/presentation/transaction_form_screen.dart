import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/utils/form_helpers.dart';
import '../../accounts/data/accounts_repository.dart';
import '../../accounts/domain/account_model.dart';
import '../data/transactions_repository.dart';
import '../domain/category_model.dart';
import '../domain/transaction_model.dart';

class TransactionFormScreen extends ConsumerStatefulWidget {
  const TransactionFormScreen({
    super.key,
    required this.accounts,
    required this.categories,
    this.existingTx,
  });

  final List<AccountModel> accounts;
  final List<CategoryModel> categories;
  final TransactionModel? existingTx;

  @override
  ConsumerState<TransactionFormScreen> createState() =>
      _TransactionFormScreenState();
}

class _TransactionFormScreenState extends ConsumerState<TransactionFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountCtrl;
  late final TextEditingController _noteCtrl;

  late String _kind;
  late int _accountId;
  int? _toAccountId;
  int? _categoryId;
  late DateTime _occurredAt;
  bool _adjustBalance = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final tx = widget.existingTx;
    _amountCtrl = TextEditingController(
      text: tx != null ? tx.amount.toStringAsFixed(2) : '',
    );
    _noteCtrl = TextEditingController(text: tx?.note ?? '');
    _kind = tx?.kind ?? 'expense';
    _accountId = tx?.accountId ?? widget.accounts.first.id;
    _toAccountId = tx?.transferToAccountId ??
        widget.accounts.where((a) => a.id != _accountId).firstOrNull?.id;
    _categoryId = tx?.categoryId ??
        widget.categories.where((c) => c.kind == _kind).firstOrNull?.id;
    _occurredAt = tx?.occurredAt ?? DateTime.now();
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_kind == 'transfer' && widget.accounts.length < 2) return;

    setState(() => _saving = true);
    try {
      final amount = double.parse(_amountCtrl.text.trim());
      final repo = ref.read(transactionsRepositoryProvider);
      if (widget.existingTx == null) {
        await repo.addTransaction(
          accountId: _accountId,
          transferToAccountId: _kind == 'transfer' ? _toAccountId : null,
          categoryId: _kind == 'transfer' ? null : _categoryId,
          kind: _kind,
          amount: amount,
          occurredAt: _occurredAt,
          note: _noteCtrl.text,
          adjustBalance: _adjustBalance,
        );
      } else {
        await repo.updateTransaction(
          oldTx: widget.existingTx!,
          accountId: _accountId,
          transferToAccountId: _kind == 'transfer' ? _toAccountId : null,
          categoryId: _kind == 'transfer' ? null : _categoryId,
          kind: _kind,
          amount: amount,
          occurredAt: _occurredAt,
          note: _noteCtrl.text,
        );
      }
      ref.invalidate(accountsProvider);
      ref.invalidate(transactionsProvider);
      if (mounted) {
        showAppSnackBar(
          context,
          widget.existingTx == null
              ? 'Transaction saved'
              : 'Transaction updated',
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showAppSnackBar(context, friendlyErrorMessage(e), isError: true);
      }
    }
  }

  Future<void> _showNewCategorySheet(List<CategoryModel> current) async {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController();
    bool saving = false;

    final createdId = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            4,
            20,
            MediaQuery.viewInsetsOf(ctx).bottom + 24,
          ),
          child: Form(
            key: formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'New ${_kind == 'income' ? 'Income' : 'Expense'} Category',
                  style: Theme.of(ctx)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: nameCtrl,
                  autofocus: true,
                  decoration: requiredInputDecoration('Category Name'),
                  validator: (v) {
                    final r = validateRequired(v, 'Category name');
                    if (r != null) return r;
                    final lower = v!.trim().toLowerCase();
                    if (current.any(
                      (c) => c.kind == _kind && c.name.toLowerCase() == lower,
                    )) {
                      return 'Category "$lower" already exists';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: saving
                      ? null
                      : () async {
                          if (!(formKey.currentState?.validate() ?? false)) {
                            return;
                          }
                          setSheetState(() => saving = true);
                          try {
                            final id = await ref
                                .read(transactionsRepositoryProvider)
                                .createCategory(
                                  name: nameCtrl.text,
                                  kind: _kind,
                                );
                            if (ctx.mounted) Navigator.pop(ctx, id);
                          } catch (e) {
                            setSheetState(() => saving = false);
                            if (mounted) {
                              showAppSnackBar(
                                context,
                                friendlyErrorMessage(e),
                                isError: true,
                              );
                            }
                          }
                        },
                  child: saving
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Save Category'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    Future<void>.delayed(const Duration(milliseconds: 300), nameCtrl.dispose);

    if (createdId != null && mounted) {
      ref.invalidate(categoriesProvider);
      setState(() => _categoryId = createdId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final liveCategories =
        ref.watch(categoriesProvider).valueOrNull ?? widget.categories;
    final kindCategories =
        liveCategories.where((c) => c.kind == _kind).toList();

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.existingTx == null ? 'Add Transaction' : 'Edit Transaction',
          ),
        ),
        body: Form(
          key: _formKey,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: 'expense',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Expense', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'income',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Income', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'transfer',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Transfer', maxLines: 1, softWrap: false),
                    ),
                  ),
                ],
                selected: {_kind},
                onSelectionChanged: (s) {
                  setState(() {
                    _kind = s.first;
                    _categoryId = liveCategories
                        .where((c) => c.kind == _kind)
                        .firstOrNull
                        ?.id;
                  });
                },
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _amountCtrl,
                autofocus: widget.existingTx == null,
                textInputAction: TextInputAction.next,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [decimalInputFormatter(decimals: 2)],
                decoration: requiredInputDecoration('Amount (₹)'),
                validator: (v) => validatePositiveNumber(v, 'Amount'),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  for (final preset in [100, 500, 1000, 5000])
                    ActionChip(
                      label: Text('+₹$preset'),
                      onPressed: () {
                        final cur = double.tryParse(_amountCtrl.text) ?? 0;
                        final next = cur + preset;
                        _amountCtrl.text = next == next.roundToDouble()
                            ? next.toStringAsFixed(0)
                            : next.toStringAsFixed(2);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 18),
              DropdownButtonFormField<int>(
                value: _accountId,
                decoration: requiredInputDecoration(
                  _kind == 'transfer' ? 'From Account' : 'Account',
                ),
                items: [
                  for (final a in widget.accounts)
                    DropdownMenuItem(value: a.id, child: Text(a.name)),
                ],
                onChanged: (v) {
                  setState(() {
                    _accountId = v!;
                    if (_toAccountId == _accountId) {
                      _toAccountId = widget.accounts
                          .where((a) => a.id != _accountId)
                          .firstOrNull
                          ?.id;
                    }
                  });
                },
              ),
              if (_kind == 'transfer') ...[
                const SizedBox(height: 16),
                if (widget.accounts.length < 2)
                  Text(
                    'Create a second account to make a transfer.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  )
                else
                  DropdownButtonFormField<int>(
                    value: _toAccountId,
                    decoration: requiredInputDecoration('To Account'),
                    items: [
                      for (final a in widget.accounts)
                        if (a.id != _accountId)
                          DropdownMenuItem(value: a.id, child: Text(a.name)),
                    ],
                    validator: (v) =>
                        v == null ? 'Destination account required' : null,
                    onChanged: (v) => setState(() => _toAccountId = v),
                  ),
              ] else ...[
                const SizedBox(height: 16),
                DropdownButtonFormField<int>(
                  value: kindCategories.any((c) => c.id == _categoryId)
                      ? _categoryId
                      : kindCategories.firstOrNull?.id,
                  decoration: requiredInputDecoration('Category'),
                  items: [
                    for (final c in kindCategories)
                      DropdownMenuItem(value: c.id, child: Text(c.name)),
                  ],
                  onChanged: (v) => setState(() => _categoryId = v),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () => _showNewCategorySheet(liveCategories),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('New Category'),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.calendar_today_outlined),
                  title: const Text('Date'),
                  subtitle: Text(
                    DateFormat('dd MMM yyyy').format(_occurredAt),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _occurredAt,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now(),
                    );
                    if (picked != null) {
                      setState(() => _occurredAt = picked);
                    }
                  },
                ),
              ),
              if (widget.existingTx == null) ...[
                const SizedBox(height: 12),
                Card(
                  child: SwitchListTile(
                    secondary: Icon(
                      _adjustBalance
                          ? Icons.account_balance_wallet_outlined
                          : Icons.history_outlined,
                    ),
                    title: const Text('Adjust Account Balance'),
                    subtitle: Text(
                      _adjustBalance
                          ? 'Updates your live account balance'
                          : 'Record only — keeps current balance unchanged',
                    ),
                    value: _adjustBalance,
                    onChanged: (v) => setState(() => _adjustBalance = v),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              TextFormField(
                controller: _noteCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Note (optional)',
                ),
              ),
              const SizedBox(height: 28),
              SizedBox(
                height: 50,
                child: FilledButton(
                  onPressed: _saving ||
                          (_kind == 'transfer' && widget.accounts.length < 2)
                      ? null
                      : _save,
                  child: _saving
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          widget.existingTx == null
                              ? 'Save Transaction'
                              : 'Update Transaction',
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
