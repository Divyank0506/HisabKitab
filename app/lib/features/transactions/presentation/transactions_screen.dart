import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/csv_exporter.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/form_helpers.dart';
import '../../../core/widgets/app_filter_chips.dart';
import '../../accounts/data/accounts_repository.dart';
import '../../accounts/domain/account_model.dart';
import '../../investments/data/investments_repository.dart';
import '../../person_ledger/data/person_ledger_repository.dart';
import '../data/transactions_repository.dart';
import '../domain/category_model.dart';
import '../domain/transaction_model.dart';
import 'transaction_form_screen.dart';

class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  final _searchCtrl = TextEditingController();
  String _filterKind = 'all';
  int? _selectedAccountId;
  String _searchQuery = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(accountsProvider);
    ref.invalidate(categoriesProvider);
    ref.invalidate(transactionsProvider);
  }

  String _dateSectionLabel(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);
    if (target == today) return 'Today';
    if (target == today.subtract(const Duration(days: 1))) return 'Yesterday';
    return DateFormat('dd MMM yyyy').format(target);
  }

  Future<void> _exportCsv(
    List<TransactionModel> items,
    Map<int, CategoryModel> categoryMap,
    Map<int, AccountModel> accountMap,
  ) async {
    final csv = CsvExporter.buildCsv(
      headers: ['Date', 'Kind', 'Category', 'Account', 'Amount', 'Note'],
      rows: [
        for (final tx in items)
          [
            DateFormat('yyyy-MM-dd HH:mm').format(tx.occurredAt),
            tx.kind,
            categoryMap[tx.categoryId]?.name ?? tx.kind,
            accountMap[tx.accountId]?.name ?? '',
            tx.amount.toStringAsFixed(2),
            tx.note ?? '',
          ],
      ],
    );
    await Clipboard.setData(ClipboardData(text: csv));
    if (mounted) {
      showAppSnackBar(context, 'Copied ${items.length} transactions as CSV');
    }
  }

  @override
  Widget build(BuildContext context) {
    final accountsAsync = ref.watch(accountsProvider);
    final categoriesAsync = ref.watch(categoriesProvider);
    final txAsync = ref.watch(transactionsProvider);

    final accounts = accountsAsync.valueOrNull ?? const <AccountModel>[];
    final categories = categoriesAsync.valueOrNull ?? const <CategoryModel>[];
    final categoryMap = {for (final c in categories) c.id: c};
    final accountMap = {for (final a in accounts) a.id: a};

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Income & Expenses'),
          actions: [
            if ((txAsync.valueOrNull ?? const []).isNotEmpty)
              IconButton(
                tooltip: 'Copy CSV',
                icon: const Icon(Icons.download_outlined),
                onPressed: () => _exportCsv(
                  txAsync.valueOrNull ?? const [],
                  categoryMap,
                  accountMap,
                ),
              ),
            IconButton(
              tooltip: 'Manage Accounts',
              icon: const Icon(Icons.account_balance_wallet_outlined),
              onPressed: () => _showAccountsSheet(context, accounts),
            ),
            const SizedBox(width: 4),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: accounts.isEmpty
              ? () => showAppSnackBar(
                    context,
                    'Create an account first.',
                    isError: true,
                  )
              : () => Navigator.of(context, rootNavigator: true).push(
                    MaterialPageRoute<void>(
                      builder: (_) => TransactionFormScreen(
                        accounts: accounts,
                        categories: categories,
                      ),
                    ),
                  ),
          icon: const Icon(Icons.add),
          label: const Text('Add Entry'),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: TextField(
                controller: _searchCtrl,
                decoration: InputDecoration(
                  hintText: 'Search by note, category, or account...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searchQuery.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _searchQuery = '');
                          },
                        ),
                ),
                onChanged: (v) => setState(() => _searchQuery = v.trim()),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      if (accounts.isNotEmpty) ...[
                        ActionChip(
                          avatar: Icon(
                            Icons.account_balance_wallet_outlined,
                            size: 16,
                            color: _selectedAccountId != null
                                ? Theme.of(context)
                                    .colorScheme
                                    .onPrimaryContainer
                                : Theme.of(context).colorScheme.primary,
                          ),
                          label: Text(
                            _selectedAccountId == null
                                ? 'All Accounts'
                                : (accountMap[_selectedAccountId]?.name ??
                                    'Account'),
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(
                              fontWeight: _selectedAccountId != null
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                          backgroundColor: _selectedAccountId != null
                              ? Theme.of(context).colorScheme.primaryContainer
                              : null,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          onPressed: () =>
                              _showAccountsSheet(context, accounts),
                        ),
                        const SizedBox(width: 8),
                      ],
                      AppFilterChips<String>(
                        padding: EdgeInsets.zero,
                        selected: _filterKind,
                        onSelected: (v) => setState(() => _filterKind = v),
                        options: const [
                          AppFilterChipOption(
                            value: 'all',
                            label: 'All',
                            icon: Icons.layers_outlined,
                          ),
                          AppFilterChipOption(
                            value: 'income',
                            label: 'Income',
                            icon: Icons.south_west,
                          ),
                          AppFilterChipOption(
                            value: 'expense',
                            label: 'Expense',
                            icon: Icons.north_east,
                          ),
                          AppFilterChipOption(
                            value: 'transfer',
                            label: 'Transfer',
                            icon: Icons.swap_horiz,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: txAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(friendlyErrorMessage(err)),
                      const SizedBox(height: 8),
                      FilledButton.tonal(
                        onPressed: _refresh,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
                data: (items) {
                  final q = _searchQuery.toLowerCase();
                  final filtered = items.where((t) {
                    if (_filterKind != 'all' && t.kind != _filterKind) {
                      return false;
                    }
                    if (_selectedAccountId != null &&
                        t.accountId != _selectedAccountId &&
                        t.transferToAccountId != _selectedAccountId) {
                      return false;
                    }
                    if (q.isNotEmpty) {
                      final cat =
                          (categoryMap[t.categoryId]?.name ?? '').toLowerCase();
                      final acc =
                          (accountMap[t.accountId]?.name ?? '').toLowerCase();
                      final note = (t.note ?? '').toLowerCase();
                      return cat.contains(q) ||
                          acc.contains(q) ||
                          note.contains(q);
                    }
                    return true;
                  }).toList();

                  if (filtered.isEmpty) {
                    return RefreshIndicator(
                      onRefresh: _refresh,
                      child: ListView(
                        children: const [
                          SizedBox(height: 80),
                          Center(
                            child: Column(
                              children: [
                                Icon(Icons.receipt_long_outlined, size: 48),
                                SizedBox(height: 8),
                                Text(
                                  'No matching transactions.\nTap "Add Entry" to log one.',
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  return RefreshIndicator(
                    onRefresh: _refresh,
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final tx = filtered[index];
                        final header = _dateSectionLabel(tx.occurredAt);
                        final prevHeader = index > 0
                            ? _dateSectionLabel(filtered[index - 1].occurredAt)
                            : null;
                        final showHeader = header != prevHeader;

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (showHeader)
                              Padding(
                                padding: const EdgeInsets.only(
                                  top: 10,
                                  bottom: 6,
                                  left: 4,
                                ),
                                child: Text(
                                  header,
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelLarge
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                              ),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: _TransactionTile(
                                tx: tx,
                                category: categoryMap[tx.categoryId],
                                account: accountMap[tx.accountId],
                                toAccount: accountMap[tx.transferToAccountId],
                                onEdit: () => Navigator.of(context, rootNavigator: true).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => TransactionFormScreen(
                                      accounts: accounts,
                                      categories: categories,
                                      existingTx: tx,
                                    ),
                                  ),
                                ),
                                onDelete: () => _confirmDeleteTx(tx),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDeleteTx(TransactionModel tx) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Transaction?'),
        content: Text(
          'This will remove the ${CurrencyFormatter.format(tx.amount)} ${tx.kind} and reverse the account balance.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.expense,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await ref.read(transactionsRepositoryProvider).deleteTransaction(tx);
      ref.invalidate(accountsProvider);
      ref.invalidate(transactionsProvider);
      if (mounted) showAppSnackBar(context, 'Transaction deleted');
    } catch (e) {
      if (mounted) showAppSnackBar(context, friendlyErrorMessage(e), isError: true);
    }
  }

  Future<void> _showAccountsSheet(
    BuildContext context,
    List<AccountModel> accounts,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Accounts',
                      style: Theme.of(ctx)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _showAddAccountDialog(context, accounts);
                    },
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Add Account'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                selected: _selectedAccountId == null,
                leading: const Icon(Icons.layers_outlined),
                title: const Text('All Accounts'),
                subtitle: Text('${accounts.length} account(s)'),
                trailing: _selectedAccountId == null
                    ? const Icon(Icons.check, size: 20)
                    : null,
                onTap: () {
                  setState(() => _selectedAccountId = null);
                  Navigator.pop(ctx);
                },
              ),
              const Divider(height: 8),
              for (final acc in accounts)
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  selected: _selectedAccountId == acc.id,
                  leading: Icon(
                    acc.isCreditCard
                        ? Icons.credit_card
                        : Icons.account_balance_wallet_outlined,
                  ),
                  title: Text(
                    acc.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    CurrencyFormatter.format(acc.balance),
                    style: AppTheme.tabularNumber.copyWith(
                      color: acc.balance < 0 ? AppColors.expense : null,
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_selectedAccountId == acc.id)
                        const Icon(Icons.check, size: 18),
                      IconButton(
                        tooltip: 'Edit / Delete Account',
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _showAddAccountDialog(
                            context,
                            accounts,
                            existing: acc,
                          );
                        },
                      ),
                    ],
                  ),
                  onTap: () {
                    setState(() => _selectedAccountId = acc.id);
                    Navigator.pop(ctx);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showAddAccountDialog(
    BuildContext context,
    List<AccountModel> existingAccounts, {
    AccountModel? existing,
  }) async {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final balanceCtrl = TextEditingController(
      text: (existing?.balance ?? 0).toStringAsFixed(2),
    );
    final limitCtrl = TextEditingController(
      text: existing?.creditLimit != null
          ? existing!.creditLimit!.toStringAsFixed(0)
          : '',
    );
    final billingDayCtrl = TextEditingController(
      text: (existing?.billingDay ?? 22).toString(),
    );
    final dueDayCtrl = TextEditingController(
      text: (existing?.dueDay ?? 12).toString(),
    );
    String type = existing?.type ?? 'bank';
    bool saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            4,
            20,
            MediaQuery.viewInsetsOf(ctx).bottom + 24,
          ),
          child: Form(
            key: formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    existing == null ? 'New Account' : 'Edit Account',
                    style: Theme.of(ctx)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: nameCtrl,
                    autofocus: true,
                    textInputAction: TextInputAction.next,
                    decoration: requiredInputDecoration('Account Name'),
                    validator: (v) {
                      final r = validateRequired(v, 'Account name');
                      if (r != null) return r;
                      final lower = v!.trim().toLowerCase();
                      if (existingAccounts.any(
                        (a) =>
                            a.id != existing?.id &&
                            a.name.toLowerCase() == lower,
                      )) {
                        return 'Account "$lower" already exists';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: type,
                    decoration: requiredInputDecoration('Type'),
                    items: const [
                      DropdownMenuItem(value: 'cash', child: Text('Cash')),
                      DropdownMenuItem(value: 'bank', child: Text('Bank')),
                      DropdownMenuItem(
                        value: 'upi',
                        child: Text('UPI / Wallet'),
                      ),
                      DropdownMenuItem(
                        value: 'broker',
                        child: Text('Broker / Demat'),
                      ),
                      DropdownMenuItem(
                        value: 'credit_card',
                        child: Text('Credit Card'),
                      ),
                      DropdownMenuItem(value: 'other', child: Text('Other')),
                    ],
                    onChanged: (v) => setDialogState(() => type = v ?? 'bank'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: balanceCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [decimalInputFormatter(decimals: 2)],
                    decoration: InputDecoration(
                      labelText: existing == null
                          ? 'Opening Balance (₹)'
                          : 'Balance (₹)',
                    ),
                    validator: (v) => validateNonNegativeNumber(
                      v,
                      existing == null ? 'Opening balance' : 'Balance',
                    ),
                  ),
                  if (type == 'credit_card') ...[
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: limitCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [decimalInputFormatter(decimals: 2)],
                      decoration:
                          requiredInputDecoration('Credit Card Limit (₹)'),
                      validator: (v) => type == 'credit_card'
                          ? validatePositiveNumber(v, 'Credit limit')
                          : null,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: billingDayCtrl,
                            keyboardType: TextInputType.number,
                            decoration:
                                requiredInputDecoration('Billing Day (1-28)'),
                            validator: (v) {
                              if (type != 'credit_card') return null;
                              final n = int.tryParse(v ?? '');
                              if (n == null || n < 1 || n > 28) {
                                return 'Enter 1-28';
                              }
                              return null;
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: dueDayCtrl,
                            keyboardType: TextInputType.number,
                            decoration:
                                requiredInputDecoration('Due Day (1-28)'),
                            validator: (v) {
                              if (type != 'credit_card') return null;
                              final n = int.tryParse(v ?? '');
                              if (n == null || n < 1 || n > 28) {
                                return 'Enter 1-28';
                              }
                              return null;
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: saving
                        ? null
                        : () async {
                            if (!(formKey.currentState?.validate() ?? false)) {
                              return;
                            }
                            setDialogState(() => saving = true);
                            try {
                              final creditLimit = type == 'credit_card'
                                  ? double.tryParse(limitCtrl.text.trim())
                                  : null;
                              final billingDay = type == 'credit_card'
                                  ? int.tryParse(billingDayCtrl.text.trim())
                                  : null;
                              final dueDay = type == 'credit_card'
                                  ? int.tryParse(dueDayCtrl.text.trim())
                                  : null;
                              if (existing == null) {
                                final balance =
                                    double.tryParse(balanceCtrl.text) ?? 0;
                                await ref
                                    .read(accountsRepositoryProvider)
                                    .createAccount(
                                      name: nameCtrl.text,
                                      type: type,
                                      initialBalance: balance,
                                      creditLimit: creditLimit,
                                      billingDay: billingDay,
                                      dueDay: dueDay,
                                    );
                              } else {
                                final balance =
                                    double.tryParse(balanceCtrl.text.trim()) ??
                                        0;
                                await ref
                                    .read(accountsRepositoryProvider)
                                    .updateAccount(
                                      accountId: existing.id,
                                      name: nameCtrl.text,
                                      type: type,
                                      balance: balance,
                                      creditLimit: creditLimit,
                                      billingDay: billingDay,
                                      dueDay: dueDay,
                                    );
                              }
                              ref.invalidate(accountsProvider);
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (mounted) {
                                showAppSnackBar(
                                  context,
                                  existing == null
                                      ? 'Account created'
                                      : 'Account updated',
                                );
                              }
                            } catch (e) {
                              setDialogState(() => saving = false);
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
                        : Text(existing == null ? 'Save Account' : 'Update'),
                  ),
                  if (existing != null) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.expense,
                        side: const BorderSide(color: AppColors.expense),
                      ),
                      icon: const Icon(Icons.delete_outline, size: 18),
                      label: const Text('Delete Account'),
                      onPressed: saving
                          ? null
                          : () async {
                              setDialogState(() => saving = true);
                              try {
                                final repo =
                                    ref.read(accountsRepositoryProvider);
                                final count = await repo
                                    .getAccountUsageCount(existing.id);
                                if (!ctx.mounted) return;
                                setDialogState(() => saving = false);

                                final allTx =
                                    ref.read(transactionsProvider).valueOrNull ??
                                        const [];
                                final allCats =
                                    ref.read(categoriesProvider).valueOrNull ??
                                        const [];
                                final allLedgers =
                                    ref.read(personLedgersProvider).valueOrNull ??
                                        const [];
                                final allInv = ref
                                        .read(investmentSummariesProvider)
                                        .valueOrNull ??
                                    const [];
                                final catMap = {
                                  for (final c in allCats) c.id: c.name,
                                };

                                final linkedTx = allTx
                                    .where(
                                      (t) =>
                                          t.accountId == existing.id ||
                                          t.transferToAccountId == existing.id,
                                    )
                                    .toList();
                                final linkedLedgers = allLedgers
                                    .where((l) => l.accountId == existing.id)
                                    .toList();
                                final linkedInvLots = <({String label, int lots})>[];
                                var invLotTotal = 0;
                                for (final s in allInv) {
                                  final c = s.lots
                                      .where((l) => l.accountId == existing.id)
                                      .length;
                                  if (c > 0) {
                                    invLotTotal += c;
                                    linkedInvLots.add((
                                      label: s.investment.symbol ??
                                          s.investment.name,
                                      lots: c,
                                    ));
                                  }
                                }
                                final shownCount = linkedTx.length +
                                    linkedLedgers.length +
                                    invLotTotal;
                                final otherCount =
                                    (count - shownCount).clamp(0, count);

                                final confirmed = await showDialog<bool>(
                                  context: ctx,
                                  builder: (dCtx) => AlertDialog(
                                    title: Text(
                                      count > 0
                                          ? 'Account In Use ($count)'
                                          : 'Delete Account?',
                                    ),
                                    content: count == 0
                                        ? Text('Delete "${existing.name}"?')
                                        : SizedBox(
                                            width: double.maxFinite,
                                            child: SingleChildScrollView(
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    '"${existing.name}" is used in the following record(s). Tap any transaction to edit its account, or delete all:',
                                                    style: Theme.of(dCtx)
                                                        .textTheme
                                                        .bodySmall,
                                                  ),
                                                  if (linkedTx.isNotEmpty) ...[
                                                    const SizedBox(height: 12),
                                                    Text(
                                                      'Cashflow (${linkedTx.length})',
                                                      style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        fontSize: 13,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 4),
                                                    for (final tx in linkedTx)
                                                      ListTile(
                                                        dense: true,
                                                        contentPadding:
                                                            EdgeInsets.zero,
                                                        title: Text(
                                                          '${tx.kind.toUpperCase()} • ${CurrencyFormatter.format(tx.amount)}',
                                                          style: const TextStyle(
                                                            fontWeight:
                                                                FontWeight.w600,
                                                            fontSize: 13,
                                                          ),
                                                        ),
                                                        subtitle: Text(
                                                          [
                                                            if (tx.kind !=
                                                                'transfer')
                                                              catMap[tx.categoryId] ??
                                                                  'Other',
                                                            DateFormat(
                                                              'dd MMM yyyy',
                                                            ).format(
                                                              tx.occurredAt,
                                                            ),
                                                            if (tx.note != null &&
                                                                tx.note!
                                                                    .isNotEmpty)
                                                              tx.note!,
                                                          ].join(' • '),
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                        ),
                                                        trailing: const Icon(
                                                          Icons.edit_outlined,
                                                          size: 16,
                                                        ),
                                                        onTap: () {
                                                          Navigator.pop(
                                                            dCtx,
                                                            false,
                                                          );
                                                          Navigator.pop(ctx);
                                                          Navigator.of(
                                                            context,
                                                            rootNavigator: true,
                                                          ).push(
                                                            MaterialPageRoute<
                                                                void>(
                                                              builder: (_) =>
                                                                  TransactionFormScreen(
                                                                accounts:
                                                                    existingAccounts,
                                                                categories:
                                                                    allCats,
                                                                existingTx: tx,
                                                              ),
                                                            ),
                                                          );
                                                        },
                                                      ),
                                                  ],
                                                  if (linkedLedgers
                                                      .isNotEmpty) ...[
                                                    const SizedBox(height: 10),
                                                    Text(
                                                      'People Ledger (${linkedLedgers.length})',
                                                      style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        fontSize: 13,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 4),
                                                    for (final l
                                                        in linkedLedgers)
                                                      Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          vertical: 3,
                                                        ),
                                                        child: Text(
                                                          '• ${l.isHoldingForThem ? 'To Pay' : 'To Receive'} • ${l.personName} • ${CurrencyFormatter.format(l.principalAmount)}',
                                                          style:
                                                              const TextStyle(
                                                            fontSize: 12.5,
                                                          ),
                                                        ),
                                                      ),
                                                  ],
                                                  if (linkedInvLots
                                                      .isNotEmpty) ...[
                                                    const SizedBox(height: 10),
                                                    Text(
                                                      'Investments ($invLotTotal lot${invLotTotal == 1 ? '' : 's'})',
                                                      style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        fontSize: 13,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 4),
                                                    for (final item
                                                        in linkedInvLots)
                                                      Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          vertical: 2,
                                                        ),
                                                        child: Text(
                                                          '• ${item.label} (${item.lots} lot${item.lots == 1 ? '' : 's'})',
                                                          style:
                                                              const TextStyle(
                                                            fontSize: 12.5,
                                                          ),
                                                        ),
                                                      ),
                                                  ],
                                                  if (otherCount > 0) ...[
                                                    const SizedBox(height: 10),
                                                    Text(
                                                      'Other linked records (ledger payments / trips): $otherCount',
                                                      style: Theme.of(dCtx)
                                                          .textTheme
                                                          .bodySmall,
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                          ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(dCtx, false),
                                        child: const Text('Cancel'),
                                      ),
                                      FilledButton(
                                        style: FilledButton.styleFrom(
                                          backgroundColor: AppColors.expense,
                                          foregroundColor: Colors.white,
                                        ),
                                        onPressed: () =>
                                            Navigator.pop(dCtx, true),
                                        child: Text(
                                          count > 0 ? 'Delete All' : 'Delete',
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirmed != true) return;

                                setDialogState(() => saving = true);
                                await repo.deleteAccount(
                                  existing.id,
                                  forceDelete: count > 0,
                                );
                                ref.invalidate(accountsProvider);
                                ref.invalidate(transactionsProvider);
                                if (ctx.mounted) Navigator.pop(ctx);
                                if (mounted) {
                                  showAppSnackBar(
                                    context,
                                    'Account deleted',
                                  );
                                }
                              } catch (e) {
                                if (ctx.mounted) {
                                  setDialogState(() => saving = false);
                                  showAppSnackBar(
                                    ctx,
                                    friendlyErrorMessage(e),
                                    isError: true,
                                  );
                                }
                              }
                            },
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );

    Future<void>.delayed(const Duration(milliseconds: 300), () {
      nameCtrl.dispose();
      balanceCtrl.dispose();
      limitCtrl.dispose();
      billingDayCtrl.dispose();
      dueDayCtrl.dispose();
    });
  }

  Future<void> _showAddTransactionDialog(
    BuildContext context,
    List<AccountModel> accounts,
    List<CategoryModel> categories, {
    TransactionModel? existingTx,
  }) async {
    final formKey = GlobalKey<FormState>();
    final amountCtrl = TextEditingController(
      text: existingTx != null ? existingTx.amount.toStringAsFixed(2) : '',
    );
    final noteCtrl = TextEditingController(text: existingTx?.note ?? '');
    String kind = existingTx?.kind ?? 'expense';
    int accountId = existingTx?.accountId ?? accounts.first.id;
    int? toAccountId = existingTx?.transferToAccountId ??
        accounts.where((a) => a.id != accountId).firstOrNull?.id;
    int? categoryId = existingTx?.categoryId ??
        categories.where((c) => c.kind == kind).firstOrNull?.id;
    DateTime occurredAt = existingTx?.occurredAt ?? DateTime.now();
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final kindCategories =
              categories.where((c) => c.kind == kind).toList();

          return AlertDialog(
            title: Text(
              existingTx == null ? 'Add Transaction' : 'Edit Transaction',
            ),
            content: SingleChildScrollView(
              child: Form(
                key: formKey,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'expense', label: Text('Expense')),
                        ButtonSegment(value: 'income', label: Text('Income')),
                        ButtonSegment(
                          value: 'transfer',
                          label: Text('Transfer'),
                        ),
                      ],
                      selected: {kind},
                      onSelectionChanged: (s) {
                        setDialogState(() {
                          kind = s.first;
                          categoryId = categories
                              .where((c) => c.kind == kind)
                              .firstOrNull
                              ?.id;
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: amountCtrl,
                      autofocus: true,
                      textInputAction: TextInputAction.next,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [decimalInputFormatter(decimals: 2)],
                      decoration: requiredInputDecoration('Amount (₹)'),
                      validator: (v) => validatePositiveNumber(v, 'Amount'),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final preset in [100, 500, 1000, 5000])
                          ActionChip(
                            label: Text('+₹$preset'),
                            visualDensity: VisualDensity.compact,
                            onPressed: () {
                              final cur = double.tryParse(amountCtrl.text) ?? 0;
                              amountCtrl.text =
                                  (cur + preset).toStringAsFixed(0);
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<int>(
                      value: accountId,
                      decoration: requiredInputDecoration(
                        kind == 'transfer' ? 'From Account' : 'Account',
                      ),
                      items: [
                        for (final a in accounts)
                          DropdownMenuItem(value: a.id, child: Text(a.name)),
                      ],
                      onChanged: (v) {
                        setDialogState(() {
                          accountId = v!;
                          if (toAccountId == accountId) {
                            toAccountId = accounts
                                .where((a) => a.id != accountId)
                                .firstOrNull
                                ?.id;
                          }
                        });
                      },
                    ),
                    if (kind == 'transfer') ...[
                      const SizedBox(height: 12),
                      if (accounts.length < 2)
                        Text(
                          'Create a second account to make a transfer.',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                            fontSize: 12,
                          ),
                        )
                      else
                        DropdownButtonFormField<int>(
                          value: toAccountId,
                          decoration: requiredInputDecoration('To Account'),
                          items: [
                            for (final a in accounts)
                              if (a.id != accountId)
                                DropdownMenuItem(
                                  value: a.id,
                                  child: Text(a.name),
                                ),
                          ],
                          validator: (v) =>
                              v == null ? 'Destination account required' : null,
                          onChanged: (v) =>
                              setDialogState(() => toAccountId = v),
                        ),
                    ] else ...[
                      const SizedBox(height: 12),
                      DropdownButtonFormField<int>(
                        value: kindCategories.any((c) => c.id == categoryId)
                            ? categoryId
                            : kindCategories.firstOrNull?.id,
                        decoration: requiredInputDecoration('Category'),
                        items: [
                          for (final c in kindCategories)
                            DropdownMenuItem(value: c.id, child: Text(c.name)),
                        ],
                        onChanged: (v) => setDialogState(() => categoryId = v),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: () async {
                            final newCatId = await _showAddCategoryDialog(
                              ctx,
                              kind,
                              categories,
                            );
                            if (newCatId != null) {
                              ref.invalidate(categoriesProvider);
                              setDialogState(() => categoryId = newCatId);
                            }
                          },
                          icon: const Icon(Icons.add, size: 16),
                          label: const Text('New Category'),
                        ),
                      ),
                    ],
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Date: ${DateFormat('dd MMM yyyy').format(occurredAt)}',
                      ),
                      trailing: const Icon(Icons.calendar_today),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: occurredAt,
                          firstDate: DateTime(2020),
                          lastDate: DateTime.now(),
                        );
                        if (picked != null) {
                          setDialogState(() => occurredAt = picked);
                        }
                      },
                    ),
                    TextFormField(
                      controller: noteCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Note (optional)'),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: saving || (kind == 'transfer' && accounts.length < 2)
                    ? null
                    : () async {
                        if (!(formKey.currentState?.validate() ?? false)) return;
                        setDialogState(() => saving = true);
                        try {
                          final amount = double.parse(amountCtrl.text.trim());
                          final repo = ref.read(transactionsRepositoryProvider);
                          if (existingTx == null) {
                            await repo.addTransaction(
                              accountId: accountId,
                              transferToAccountId:
                                  kind == 'transfer' ? toAccountId : null,
                              categoryId:
                                  kind == 'transfer' ? null : categoryId,
                              kind: kind,
                              amount: amount,
                              occurredAt: occurredAt,
                              note: noteCtrl.text,
                            );
                          } else {
                            await repo.updateTransaction(
                              oldTx: existingTx,
                              accountId: accountId,
                              transferToAccountId:
                                  kind == 'transfer' ? toAccountId : null,
                              categoryId:
                                  kind == 'transfer' ? null : categoryId,
                              kind: kind,
                              amount: amount,
                              occurredAt: occurredAt,
                              note: noteCtrl.text,
                            );
                          }
                          ref.invalidate(accountsProvider);
                          ref.invalidate(transactionsProvider);
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            showAppSnackBar(
                              context,
                              existingTx == null
                                  ? 'Transaction saved'
                                  : 'Transaction updated',
                            );
                          }
                        } catch (e) {
                          setDialogState(() => saving = false);
                          if (mounted) {
                            showAppSnackBar(context, friendlyErrorMessage(e), isError: true);
                          }
                        }
                      },
                child: saving
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Save'),
              ),
            ],
          );
        },
      ),
    );

    Future<void>.delayed(const Duration(milliseconds: 300), () {
      amountCtrl.dispose();
      noteCtrl.dispose();
    });
  }

  Future<int?> _showAddCategoryDialog(
    BuildContext context,
    String kind,
    List<CategoryModel> existing,
  ) async {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController();
    int? createdId;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('New ${kind == 'income' ? 'Income' : 'Expense'} Category'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: nameCtrl,
            autofocus: true,
            decoration: requiredInputDecoration('Category Name'),
            validator: (v) {
              final r = validateRequired(v, 'Category name');
              if (r != null) return r;
              final lower = v!.trim().toLowerCase();
              if (existing.any(
                (c) => c.kind == kind && c.name.toLowerCase() == lower,
              )) {
                return 'Category "$lower" already exists';
              }
              return null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              if (!(formKey.currentState?.validate() ?? false)) return;
              createdId = await ref
                  .read(transactionsRepositoryProvider)
                  .createCategory(name: nameCtrl.text, kind: kind);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    Future<void>.delayed(const Duration(milliseconds: 300), () {
      nameCtrl.dispose();
    });
    return createdId;
  }
}

class _TransactionTile extends StatelessWidget {
  const _TransactionTile({
    required this.tx,
    this.category,
    this.account,
    this.toAccount,
    required this.onEdit,
    required this.onDelete,
  });

  final TransactionModel tx;
  final CategoryModel? category;
  final AccountModel? account;
  final AccountModel? toAccount;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final isIncome = tx.kind == 'income';
    final isTransfer = tx.kind == 'transfer';
    final color = isIncome
        ? AppColors.income
        : (isTransfer ? AppColors.transfer : AppColors.expense);
    final prefix = isIncome ? '+' : (isTransfer ? '' : '-');
    final title = isTransfer
        ? '${account?.name ?? 'Account'} → ${toAccount?.name ?? 'Account'}'
        : (category?.name ?? tx.kind.toUpperCase());

    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.12),
          child: Icon(
            isIncome
                ? Icons.arrow_downward_rounded
                : (isTransfer
                    ? Icons.swap_horiz_rounded
                    : Icons.arrow_upward_rounded),
            color: color,
          ),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          [
            account?.name ?? '',
            DateFormat('hh:mm a').format(tx.occurredAt),
            if (tx.note != null && tx.note!.isNotEmpty) tx.note!,
          ].where((s) => s.isNotEmpty).join(' • '),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$prefix${CurrencyFormatter.format(tx.amount)}',
              style: AppTheme.tabularNumber.copyWith(
                color: color,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            IconButton(
              tooltip: 'Edit',
              icon: const Icon(Icons.edit_outlined, size: 18),
              onPressed: onEdit,
            ),
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline, size: 18),
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.account,
    required this.isSelected,
    required this.onTap,
    required this.onEdit,
  });

  final AccountModel account;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onEdit;

  IconData get _icon => switch (account.type) {
        'cash' => Icons.payments_outlined,
        'bank' => Icons.account_balance_outlined,
        'upi' => Icons.qr_code_2_rounded,
        'broker' => Icons.candlestick_chart_outlined,
        _ => Icons.account_balance_wallet_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final borderColor =
        isSelected ? AppColors.primary : const Color(0xFFE2E8F0);
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: borderColor, width: isSelected ? 2 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(_icon, size: 15, color: AppColors.primary),
                  const SizedBox(width: 6),
                  Text(
                    account.name,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(width: 4),
                  InkWell(
                    onTap: onEdit,
                    child: const Icon(Icons.edit_outlined, size: 13),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                CurrencyFormatter.format(account.balance),
                style: AppTheme.tabularNumber.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
