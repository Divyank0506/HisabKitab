import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/form_helpers.dart';
import '../../accounts/data/accounts_repository.dart';
import '../../auth/data/auth_repository.dart';
import '../../transactions/data/transactions_repository.dart';

class BudgetModel {
  const BudgetModel({
    required this.id,
    required this.categoryId,
    required this.monthlyLimit,
  });

  final int id;
  final int categoryId;
  final double monthlyLimit;

  factory BudgetModel.fromJson(Map<String, dynamic> json) => BudgetModel(
        id: (json['BudgetID'] as num).toInt(),
        categoryId: (json['CategoryID'] as num).toInt(),
        monthlyLimit: (json['MonthlyLimit'] as num).toDouble(),
      );
}

class RecurringRuleModel {
  const RecurringRuleModel({
    required this.id,
    required this.title,
    required this.kind,
    required this.accountId,
    this.categoryId,
    required this.amount,
    required this.dayOfMonth,
    this.note,
  });

  final int id;
  final String title;
  final String kind;
  final int accountId;
  final int? categoryId;
  final double amount;
  final int dayOfMonth;
  final String? note;

  factory RecurringRuleModel.fromJson(Map<String, dynamic> json) =>
      RecurringRuleModel(
        id: (json['RecurringRuleID'] as num).toInt(),
        title: json['Title'] as String,
        kind: json['TransactionKind'] as String,
        accountId: (json['AccountID'] as num).toInt(),
        categoryId: (json['CategoryID'] as num?)?.toInt(),
        amount: (json['Amount'] as num).toDouble(),
        dayOfMonth: (json['DayOfMonth'] as num).toInt(),
        note: json['Note'] as String?,
      );
}

final budgetsProvider = FutureProvider<List<BudgetModel>>((ref) async {
  final token = ref.read(authSessionProvider)?.token;
  if (!SupabaseConfig.isConfigured || SupabaseConfig.demoMode || token == null) {
    return const [];
  }
  final rows = await Supabase.instance.client.rpc<List<dynamic>>(
    'PR_TXN_Budget_SelectByUser',
    params: {'p_token': token},
  );
  return rows
      .map((e) => BudgetModel.fromJson(e as Map<String, dynamic>))
      .toList();
});

final recurringRulesProvider =
    FutureProvider<List<RecurringRuleModel>>((ref) async {
  final token = ref.read(authSessionProvider)?.token;
  if (!SupabaseConfig.isConfigured || SupabaseConfig.demoMode || token == null) {
    return const [];
  }
  final rows = await Supabase.instance.client.rpc<List<dynamic>>(
    'PR_TXN_RecurringRule_SelectByUser',
    params: {'p_token': token},
  );
  return rows
      .map((e) => RecurringRuleModel.fromJson(e as Map<String, dynamic>))
      .toList();
});

class BudgetsAndRecurringScreen extends ConsumerWidget {
  const BudgetsAndRecurringScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final budgetsAsync = ref.watch(budgetsProvider);
    final rulesAsync = ref.watch(recurringRulesProvider);
    final categories = ref.watch(categoriesProvider).valueOrNull ?? const [];
    final accounts = ref.watch(accountsProvider).valueOrNull ?? const [];
    final transactions =
        ref.watch(transactionsProvider).valueOrNull ?? const [];
    final catMap = {for (final c in categories) c.id: c.name};
    final accMap = {for (final a in accounts) a.id: a.name};

    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month);
    final spentByCat = <int, double>{};
    for (final tx in transactions) {
      if (tx.kind == 'expense' &&
          tx.categoryId != null &&
          !tx.occurredAt.isBefore(monthStart)) {
        spentByCat[tx.categoryId!] =
            (spentByCat[tx.categoryId!] ?? 0) + tx.amount;
      }
    }

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Budgets & Recurring'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Monthly Budgets'),
              Tab(text: 'Recurring Entries'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            // TAB 1: Monthly Budgets
            Scaffold(
              floatingActionButton: FloatingActionButton.extended(
                onPressed: categories.where((c) => c.kind == 'expense').isEmpty
                    ? null
                    : () => _showAddBudgetSheet(context, ref),
                icon: const Icon(Icons.add),
                label: const Text('Set Budget'),
              ),
              body: budgetsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text(friendlyErrorMessage(e))),
                data: (budgets) {
                  if (budgets.isEmpty) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'No monthly budgets set yet.\nTap "Set Budget" to track spending limits per category.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                    itemCount: budgets.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, idx) {
                      final b = budgets[idx];
                      final spent = spentByCat[b.categoryId] ?? 0;
                      final ratio = (spent / b.monthlyLimit).clamp(0.0, 1.0);
                      final pct = (spent / b.monthlyLimit) * 100;
                      final color = pct >= 100
                          ? AppColors.expense
                          : (pct >= 80
                              ? AppColors.safekeeping
                              : AppColors.income);
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      catMap[b.categoryId] ?? 'Category',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                  if (pct >= 80)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: color.withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        pct >= 100 ? 'OVER LIMIT' : 'NEAR LIMIT',
                                        style: TextStyle(
                                          color: color,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 18,
                                      color: AppColors.expense,
                                    ),
                                    onPressed: () async {
                                      final token =
                                          ref.read(authSessionProvider)?.token;
                                      if (token == null) return;
                                      await Supabase.instance.client.rpc<bool>(
                                        'PR_TXN_Budget_Delete',
                                        params: {
                                          'p_token': token,
                                          'p_budgetid': b.id,
                                        },
                                      );
                                      ref.invalidate(budgetsProvider);
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: ratio,
                                  minHeight: 8,
                                  color: color,
                                  backgroundColor:
                                      color.withValues(alpha: 0.14),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '${CurrencyFormatter.format(spent)} of ${CurrencyFormatter.format(b.monthlyLimit)} (${pct.toStringAsFixed(0)}%)',
                                style: AppTheme.tabularNumber.copyWith(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: color,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),

            // TAB 2: Recurring Rules (1-tap Log Now)
            Scaffold(
              floatingActionButton: FloatingActionButton.extended(
                onPressed: accounts.isEmpty
                    ? null
                    : () => _showAddRuleSheet(context, ref),
                icon: const Icon(Icons.add),
                label: const Text('Add Rule'),
              ),
              body: rulesAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text(friendlyErrorMessage(e))),
                data: (rules) {
                  if (rules.isEmpty) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'No recurring entries yet.\nAdd monthly rent, Wi-Fi, bills, or SIP reminders for 1-tap logging.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                    itemCount: rules.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, idx) {
                      final r = rules[idx];
                      final color = r.kind == 'income'
                          ? AppColors.income
                          : AppColors.expense;
                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: color.withValues(alpha: 0.14),
                            child: Text(
                              '${r.dayOfMonth}',
                              style: TextStyle(
                                color: color,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          title: Text(
                            r.title,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            '${CurrencyFormatter.format(r.amount)} • ${accMap[r.accountId] ?? 'Account'} • Day ${r.dayOfMonth}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              FilledButton.tonal(
                                onPressed: () async {
                                  try {
                                    await ref
                                        .read(transactionsRepositoryProvider)
                                        .addTransaction(
                                          accountId: r.accountId,
                                          categoryId: r.categoryId,
                                          kind: r.kind,
                                          amount: r.amount,
                                          occurredAt: DateTime.now(),
                                          note: r.note ?? r.title,
                                        );
                                    ref.invalidate(accountsProvider);
                                    ref.invalidate(transactionsProvider);
                                    if (context.mounted) {
                                      showAppSnackBar(
                                        context,
                                        'Logged "${r.title}"',
                                      );
                                    }
                                  } catch (e) {
                                    if (context.mounted) {
                                      showAppSnackBar(
                                        context,
                                        friendlyErrorMessage(e),
                                        isError: true,
                                      );
                                    }
                                  }
                                },
                                child: const Text('Log Now'),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 18,
                                  color: AppColors.expense,
                                ),
                                onPressed: () async {
                                  final token =
                                      ref.read(authSessionProvider)?.token;
                                  if (token == null) return;
                                  await Supabase.instance.client.rpc<bool>(
                                    'PR_TXN_RecurringRule_Delete',
                                    params: {
                                      'p_token': token,
                                      'p_recurringruleid': r.id,
                                    },
                                  );
                                  ref.invalidate(recurringRulesProvider);
                                },
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAddBudgetSheet(BuildContext context, WidgetRef ref) async {
    final expCats = (ref.read(categoriesProvider).valueOrNull ?? const [])
        .where((c) => c.kind == 'expense')
        .toList();
    if (expCats.isEmpty) return;

    final formKey = GlobalKey<FormState>();
    final limitCtrl = TextEditingController();
    int categoryId = expCats.first.id;
    bool saving = false;

    await showModalBottomSheet<void>(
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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Set Monthly Budget',
                  style: Theme.of(ctx)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<int>(
                  initialValue: categoryId,
                  decoration: requiredInputDecoration('Expense Category'),
                  items: [
                    for (final c in expCats)
                      DropdownMenuItem(value: c.id, child: Text(c.name)),
                  ],
                  onChanged: (v) => setSheetState(() => categoryId = v!),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: limitCtrl,
                  autofocus: true,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [decimalInputFormatter(decimals: 2)],
                  decoration: requiredInputDecoration('Monthly Limit (₹)'),
                  validator: (v) => validatePositiveNumber(v, 'Limit'),
                ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: saving
                      ? null
                      : () async {
                          if (!(formKey.currentState?.validate() ?? false)) {
                            return;
                          }
                          final token = ref.read(authSessionProvider)?.token;
                          if (token == null) return;
                          setSheetState(() => saving = true);
                          try {
                            await Supabase.instance.client.rpc<int>(
                              'PR_TXN_Budget_Upsert',
                              params: {
                                'p_token': token,
                                'p_categoryid': categoryId,
                                'p_monthlylimit':
                                    double.parse(limitCtrl.text.trim()),
                              },
                            );
                            ref.invalidate(budgetsProvider);
                            if (ctx.mounted) Navigator.pop(ctx);
                          } catch (e) {
                            setSheetState(() => saving = false);
                            if (context.mounted) {
                              showAppSnackBar(
                                context,
                                friendlyErrorMessage(e),
                                isError: true,
                              );
                            }
                          }
                        },
                  child: const Text('Save Budget'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    Future<void>.delayed(const Duration(milliseconds: 300), () {
      limitCtrl.dispose();
    });
  }

  Future<void> _showAddRuleSheet(BuildContext context, WidgetRef ref) async {
    final accounts = ref.read(accountsProvider).valueOrNull ?? const [];
    final categories = ref.read(categoriesProvider).valueOrNull ?? const [];
    if (accounts.isEmpty) return;

    final formKey = GlobalKey<FormState>();
    final titleCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final dayCtrl = TextEditingController(text: '1');
    final noteCtrl = TextEditingController();
    String kind = 'expense';
    int accountId = accounts.first.id;
    int? categoryId =
        categories.where((c) => c.kind == kind).firstOrNull?.id;
    bool saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final kindCats = categories.where((c) => c.kind == kind).toList();
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              4,
              20,
              MediaQuery.viewInsetsOf(ctx).bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'New Recurring Rule',
                      style: Theme.of(ctx)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: 'expense', label: Text('Expense')),
                        ButtonSegment(value: 'income', label: Text('Income')),
                      ],
                      selected: {kind},
                      onSelectionChanged: (s) => setSheetState(() {
                        kind = s.first;
                        categoryId = categories
                            .where((c) => c.kind == kind)
                            .firstOrNull
                            ?.id;
                      }),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: titleCtrl,
                      decoration: requiredInputDecoration(
                        'Title',
                        hintText: 'e.g. Wi-Fi Bill, Rent, SIP',
                      ),
                      validator: (v) => validateRequired(v, 'Title'),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: amountCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            inputFormatters: [
                              decimalInputFormatter(decimals: 2),
                            ],
                            decoration: requiredInputDecoration('Amount (₹)'),
                            validator: (v) =>
                                validatePositiveNumber(v, 'Amount'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: dayCtrl,
                            keyboardType: TextInputType.number,
                            decoration: requiredInputDecoration('Day (1-28)'),
                            validator: (v) {
                              final d = int.tryParse(v ?? '');
                              if (d == null || d < 1 || d > 28) return '1-28';
                              return null;
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      initialValue: accountId,
                      decoration: requiredInputDecoration('Account'),
                      items: [
                        for (final a in accounts)
                          DropdownMenuItem(value: a.id, child: Text(a.name)),
                      ],
                      onChanged: (v) => setSheetState(() => accountId = v!),
                    ),
                    if (kindCats.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      DropdownButtonFormField<int>(
                        initialValue:
                            kindCats.any((c) => c.id == categoryId)
                                ? categoryId
                                : kindCats.first.id,
                        decoration: requiredInputDecoration('Category'),
                        items: [
                          for (final c in kindCats)
                            DropdownMenuItem(value: c.id, child: Text(c.name)),
                        ],
                        onChanged: (v) => setSheetState(() => categoryId = v),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: noteCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Note (optional)'),
                    ),
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: saving
                          ? null
                          : () async {
                              if (!(formKey.currentState?.validate() ??
                                  false)) {
                                return;
                              }
                              final token =
                                  ref.read(authSessionProvider)?.token;
                              if (token == null) return;
                              setSheetState(() => saving = true);
                              try {
                                await Supabase.instance.client.rpc<int>(
                                  'PR_TXN_RecurringRule_Insert',
                                  params: {
                                    'p_token': token,
                                    'p_title': titleCtrl.text.trim(),
                                    'p_transactionkind': kind,
                                    'p_accountid': accountId,
                                    'p_amount':
                                        double.parse(amountCtrl.text.trim()),
                                    'p_dayofmonth':
                                        int.parse(dayCtrl.text.trim()),
                                    'p_categoryid': categoryId,
                                    'p_note': noteCtrl.text.trim(),
                                  },
                                );
                                ref.invalidate(recurringRulesProvider);
                                if (ctx.mounted) Navigator.pop(ctx);
                              } catch (e) {
                                setSheetState(() => saving = false);
                                if (context.mounted) {
                                  showAppSnackBar(
                                    context,
                                    friendlyErrorMessage(e),
                                    isError: true,
                                  );
                                }
                              }
                            },
                      child: const Text('Save Rule'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );

    Future<void>.delayed(const Duration(milliseconds: 300), () {
      titleCtrl.dispose();
      amountCtrl.dispose();
      dayCtrl.dispose();
      noteCtrl.dispose();
    });
  }
}
