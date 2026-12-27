import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/form_helpers.dart';
import '../../accounts/data/accounts_repository.dart';
import '../../accounts/domain/account_model.dart';
import '../../person_ledger/data/person_ledger_repository.dart';
import '../../transactions/data/transactions_repository.dart';
import '../../transactions/presentation/transaction_form_screen.dart';
import '../data/credit_card_emi_repository.dart';
import '../domain/credit_card_emi_model.dart';

class CreditCardsScreen extends ConsumerWidget {
  const CreditCardsScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(accountsProvider);
    ref.invalidate(creditCardEmisProvider);
    ref.invalidate(transactionsProvider);
    ref.invalidate(personLedgersProvider);
  }

  int _daysUntilDayOfMonth(int dayOfMonth) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    var target = DateTime(now.year, now.month, dayOfMonth.clamp(1, 28));
    if (target.isBefore(today)) {
      target = DateTime(now.year, now.month + 1, dayOfMonth.clamp(1, 28));
    }
    return target.difference(today).inDays;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allAccounts = ref.watch(accountsProvider).valueOrNull ?? const [];
    final cards = allAccounts.where((a) => a.isCreditCard).toList();
    final emisAsync = ref.watch(creditCardEmisProvider);
    final transactions =
        ref.watch(transactionsProvider).valueOrNull ?? const [];
    final categories = ref.watch(categoriesProvider).valueOrNull ?? const [];

    return Scaffold(
      appBar: AppBar(title: const Text('Credit Cards & EMIs')),
      floatingActionButton: cards.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _showAddEmiSheet(context, ref, cards),
              icon: const Icon(Icons.add),
              label: const Text('Add EMI'),
            ),
      body: RefreshIndicator(
        onRefresh: () => _refresh(ref),
        child: cards.isEmpty
            ? ListView(
                padding: const EdgeInsets.all(32),
                children: [
                  const SizedBox(height: 60),
                  Icon(
                    Icons.credit_card_outlined,
                    size: 56,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'No Credit Cards Yet',
                    textAlign: TextAlign.center,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Go to Cashflow → Add Account → choose Type "Credit Card" and enter your Credit Limit, Billing Day (22), and Due Day (12).',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              )
            : emisAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => Center(
                  child: Text(friendlyErrorMessage(err)),
                ),
                data: (emis) {
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                    itemCount: cards.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 14),
                    itemBuilder: (context, index) {
                      final card = cards[index];
                      final cardEmis =
                          emis.where((e) => e.accountId == card.id).toList();
                      final activeEmis =
                          cardEmis.where((e) => e.isActive).toList();

                      // Current owed balance from card transactions (negative balance = spent)
                      final cardOwed =
                          card.balance < 0 ? -card.balance : 0.0;
                      // Remaining principal blocked by active EMIs
                      final emiBlocked = activeEmis.fold<double>(
                        0,
                        (s, e) => s + e.remainingPrincipalBlocked,
                      );
                      final usedLimit = cardOwed + emiBlocked;
                      final totalLimit = card.creditLimit ?? 0;
                      final availableLimit = totalLimit > 0
                          ? (totalLimit - usedLimit).clamp(0.0, totalLimit)
                          : 0.0;
                      final utilRatio = totalLimit > 0
                          ? (usedLimit / totalLimit).clamp(0.0, 1.0)
                          : 0.0;
                      final utilColor = utilRatio >= 0.8
                          ? AppColors.expense
                          : (utilRatio >= 0.5
                              ? AppColors.safekeeping
                              : AppColors.income);

                      // Monthly EMIs included in bill due (self + friend, incl. 1st EMI fee)
                      final monthlyEmiTotal = activeEmis.fold<double>(
                        0,
                        (s, e) => s + e.nextInstallmentAmount,
                      );
                      final friendEmiMonthly = activeEmis
                          .where((e) => e.isForFriend)
                          .fold<double>(
                            0,
                            (s, e) => s + e.nextInstallmentAmount,
                          );

                      final billingDay = card.billingDay ?? 22;
                      final dueDay = card.dueDay ?? 12;
                      final daysToDue = _daysUntilDayOfMonth(dueDay);

                      // Personal card expenses this month
                      final now = DateTime.now();
                      final thisMonthStart = DateTime(now.year, now.month);
                      final monthPersonalSpend = transactions
                          .where((t) =>
                              t.accountId == card.id &&
                              t.kind == 'expense' &&
                              !t.occurredAt.isBefore(thisMonthStart))
                          .fold<double>(0, (s, t) => s + t.amount);

                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Header
                              Row(
                                children: [
                                  CircleAvatar(
                                    backgroundColor:
                                        utilColor.withValues(alpha: 0.14),
                                    child: Icon(
                                      Icons.credit_card,
                                      color: utilColor,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          card.name,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(
                                                  fontWeight: FontWeight.w700),
                                        ),
                                        Text(
                                          'Bill: ${billingDay}th • Due: ${dueDay}th ($daysToDue days left)',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                  FilledButton.tonal(
                                    onPressed: () {
                                      Navigator.of(context, rootNavigator: true)
                                          .push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => TransactionFormScreen(
                                            accounts: allAccounts,
                                            categories: categories,
                                          ),
                                        ),
                                      );
                                    },
                                    child: const Text('Pay Bill'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),

                              // Credit Limit Usage
                              if (totalLimit > 0) ...[
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Used: ${CurrencyFormatter.format(usedLimit)}',
                                      style: AppTheme.tabularNumber.copyWith(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: utilColor,
                                      ),
                                    ),
                                    Text(
                                      'Limit: ${CurrencyFormatter.format(totalLimit)}',
                                      style: AppTheme.tabularNumber.copyWith(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: LinearProgressIndicator(
                                    value: utilRatio,
                                    minHeight: 10,
                                    color: utilColor,
                                    backgroundColor:
                                        utilColor.withValues(alpha: 0.14),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Available to Spend: ${CurrencyFormatter.format(availableLimit)}',
                                  style: AppTheme.tabularNumber.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.income,
                                  ),
                                ),
                              ] else
                                Text(
                                  'Tip: Edit this account in Cashflow to set your Credit Limit.',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),

                              const Divider(height: 24),

                              // Bill Breakdown
                              _BillRow(
                                label: 'Personal Spends (This Month)',
                                value:
                                    CurrencyFormatter.format(monthPersonalSpend),
                              ),
                              const SizedBox(height: 6),
                              _BillRow(
                                label: friendEmiMonthly > 0
                                    ? 'Monthly EMIs (incl. friend)'
                                    : 'Monthly EMIs',
                                value: CurrencyFormatter.format(monthlyEmiTotal),
                              ),
                              if (friendEmiMonthly > 0) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Friend EMI (${CurrencyFormatter.format(friendEmiMonthly)}/mo) is included in bill due and excluded from your personal Expense charts.',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(color: AppColors.lending),
                                ),
                              ],
                              const SizedBox(height: 8),
                              _BillRow(
                                label: 'Card Balance Owed',
                                value: CurrencyFormatter.format(cardOwed),
                                bold: true,
                                valueColor: cardOwed > 0
                                    ? AppColors.expense
                                    : AppColors.income,
                              ),

                              // Active & Closed EMIs
                              if (cardEmis.isNotEmpty) ...[
                                const Divider(height: 24),
                                Text(
                                  'EMIs on This Card (${activeEmis.length} active)',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 10),
                                for (final emi in cardEmis)
                                  _EmiTile(
                                    emi: emi,
                                    onMarkPaid: emi.isActive
                                        ? () async {
                                            try {
                                              await ref
                                                  .read(
                                                    creditCardEmiRepositoryProvider,
                                                  )
                                                  .markInstallmentPaid(emi.id);
                                              ref.invalidate(
                                                creditCardEmisProvider,
                                              );
                                              if (context.mounted) {
                                                showAppSnackBar(
                                                  context,
                                                  'Marked 1 installment paid',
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
                                          }
                                        : null,
                                    onDelete: () async {
                                      final ok = await showDialog<bool>(
                                        context: context,
                                        builder: (ctx) => AlertDialog(
                                          title: const Text('Delete EMI?'),
                                          content: Text(
                                            'Remove "${emi.title}" from this card?',
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(ctx, false),
                                              child: const Text('Cancel'),
                                            ),
                                            FilledButton(
                                              style: FilledButton.styleFrom(
                                                backgroundColor:
                                                    AppColors.expense,
                                                foregroundColor: Colors.white,
                                              ),
                                              onPressed: () =>
                                                  Navigator.pop(ctx, true),
                                              child: const Text('Delete'),
                                            ),
                                          ],
                                        ),
                                      );
                                      if (ok != true) return;
                                      try {
                                        await ref
                                            .read(
                                              creditCardEmiRepositoryProvider,
                                            )
                                            .deleteEmi(emi.id);
                                        ref.invalidate(creditCardEmisProvider);
                                        if (context.mounted) {
                                          showAppSnackBar(
                                            context,
                                            'EMI deleted',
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
                                  ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
      ),
    );
  }

  Future<void> _showAddEmiSheet(
    BuildContext context,
    WidgetRef ref,
    List<AccountModel> cards,
  ) async {
    final formKey = GlobalKey<FormState>();
    final titleCtrl = TextEditingController();
    final personCtrl = TextEditingController();
    final principalCtrl = TextEditingController();
    final monthlyCtrl = TextEditingController();
    final interestCtrl = TextEditingController(text: '0');
    final processingFeeCtrl = TextEditingController(text: '0');
    final tenureCtrl = TextEditingController(text: '12');
    final paidMonthsCtrl = TextEditingController(text: '0');
    final noteCtrl = TextEditingController();
    int accountId = cards.first.id;
    bool isForFriend = false;
    DateTime startDate = DateTime.now();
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
          child: SingleChildScrollView(
            child: Form(
              key: formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Add Credit Card EMI',
                    style: Theme.of(ctx)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<int>(
                    value: accountId,
                    decoration: requiredInputDecoration('Credit Card'),
                    items: [
                      for (final c in cards)
                        DropdownMenuItem(value: c.id, child: Text(c.name)),
                    ],
                    onChanged: (v) => setSheetState(() => accountId = v!),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: titleCtrl,
                    decoration: requiredInputDecoration(
                      'EMI Title',
                      hintText: 'e.g. Rahul Laptop EMI',
                    ),
                    validator: (v) => validateRequired(v, 'EMI title'),
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('For a Friend?'),
                    subtitle: const Text(
                      'Excluded from personal Expense charts & auto-added to People Ledger',
                    ),
                    value: isForFriend,
                    onChanged: (v) => setSheetState(() => isForFriend = v),
                  ),
                  if (isForFriend) ...[
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: personCtrl,
                      decoration: requiredInputDecoration('Friend Name'),
                      validator: (v) => isForFriend
                          ? validateRequired(v, 'Friend name')
                          : null,
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: principalCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [decimalInputFormatter(decimals: 2)],
                          decoration: requiredInputDecoration('Principal (₹)'),
                          validator: (v) =>
                              validatePositiveNumber(v, 'Principal'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: monthlyCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [decimalInputFormatter(decimals: 2)],
                          decoration:
                              requiredInputDecoration('Monthly EMI (₹)'),
                          validator: (v) =>
                              validatePositiveNumber(v, 'Monthly EMI'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: interestCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [decimalInputFormatter(decimals: 2)],
                          decoration: const InputDecoration(
                            labelText: 'Interest+GST / mo',
                          ),
                          validator: (v) =>
                              validateNonNegativeNumber(v, 'Interest/GST'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: tenureCtrl,
                          keyboardType: TextInputType.number,
                          decoration: requiredInputDecoration('Months'),
                          validator: (v) {
                            final n = int.tryParse(v ?? '');
                            if (n == null || n < 1) return 'Min 1';
                            return null;
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: processingFeeCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [decimalInputFormatter(decimals: 2)],
                          decoration: const InputDecoration(
                            labelText: '1st EMI Processing Fee',
                            helperText: 'One-time fee + GST',
                          ),
                          validator: (v) => validateNonNegativeNumber(
                            v,
                            'Processing fee',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: paidMonthsCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Already Paid Months',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.event_outlined),
                      title: const Text('Start Date'),
                      subtitle: Text(DateFormat('dd MMM yyyy').format(startDate)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: startDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime.now().add(const Duration(days: 60)),
                        );
                        if (picked != null) {
                          setSheetState(() => startDate = picked);
                        }
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: noteCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Note (optional)'),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    height: 48,
                    child: FilledButton(
                      onPressed: saving
                          ? null
                          : () async {
                              if (!(formKey.currentState?.validate() ??
                                  false)) {
                                return;
                              }
                              setSheetState(() => saving = true);
                              try {
                                await ref
                                    .read(creditCardEmiRepositoryProvider)
                                    .createEmi(
                                      accountId: accountId,
                                      title: titleCtrl.text,
                                      principalAmount: double.parse(
                                        principalCtrl.text.trim(),
                                      ),
                                      monthlyAmount: double.parse(
                                        monthlyCtrl.text.trim(),
                                      ),
                                      interestAndGstPerMonth: double.tryParse(
                                            interestCtrl.text.trim(),
                                          ) ??
                                          0,
                                      processingFee: double.tryParse(
                                            processingFeeCtrl.text.trim(),
                                          ) ??
                                          0,
                                      tenureMonths:
                                          int.parse(tenureCtrl.text.trim()),
                                      paidMonths: int.tryParse(
                                            paidMonthsCtrl.text.trim(),
                                          ) ??
                                          0,
                                      startDate: startDate,
                                      isForFriend: isForFriend,
                                      personName: personCtrl.text,
                                      note: noteCtrl.text,
                                    );
                                ref.invalidate(creditCardEmisProvider);
                                ref.invalidate(personLedgersProvider);
                                if (ctx.mounted) Navigator.pop(ctx);
                                if (context.mounted) {
                                  showAppSnackBar(context, 'EMI added');
                                }
                              } catch (e) {
                                setSheetState(() => saving = false);
                                if (ctx.mounted) {
                                  showAppSnackBar(
                                    ctx,
                                    friendlyErrorMessage(e),
                                    isError: true,
                                  );
                                }
                              }
                            },
                      child: saving
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Save EMI'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    Future<void>.delayed(const Duration(milliseconds: 300), () {
      titleCtrl.dispose();
      personCtrl.dispose();
      principalCtrl.dispose();
      monthlyCtrl.dispose();
      interestCtrl.dispose();
      processingFeeCtrl.dispose();
      tenureCtrl.dispose();
      paidMonthsCtrl.dispose();
      noteCtrl.dispose();
    });
  }
}

class _BillRow extends StatelessWidget {
  const _BillRow({
    required this.label,
    required this.value,
    this.bold = false,
    this.valueColor,
  });

  final String label;
  final String value;
  final bool bold;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
        Text(
          value,
          style: AppTheme.tabularNumber.copyWith(
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            color: valueColor,
          ),
        ),
      ],
    );
  }
}

class _EmiTile extends StatelessWidget {
  const _EmiTile({
    required this.emi,
    this.onMarkPaid,
    required this.onDelete,
  });

  final CreditCardEmiModel emi;
  final VoidCallback? onMarkPaid;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final progress = emi.tenureMonths > 0
        ? (emi.paidMonths / emi.tenureMonths).clamp(0.0, 1.0)
        : 0.0;
    final color = emi.isActive
        ? (emi.isForFriend ? AppColors.lending : AppColors.investment)
        : AppColors.income;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  emi.title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              if (emi.isForFriend)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.lending.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    emi.personName?.isNotEmpty == true
                        ? 'Friend: ${emi.personName}'
                        : 'Friend',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: AppColors.lending,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${CurrencyFormatter.format(emi.totalMonthlyOutflow)}/mo'
            '${emi.interestAndGstPerMonth > 0 ? ' (incl. ${CurrencyFormatter.format(emi.interestAndGstPerMonth)} int/GST)' : ''}'
            ' • ${emi.paidMonths}/${emi.tenureMonths} paid',
            style: AppTheme.tabularNumber.copyWith(fontSize: 12),
          ),
          if (emi.processingFee > 0) ...[
            const SizedBox(height: 2),
            Text(
              emi.paidMonths == 0
                  ? '1st EMI includes Processing Fee: ${CurrencyFormatter.format(emi.processingFee)} (Next bill: ${CurrencyFormatter.format(emi.nextInstallmentAmount)})'
                  : '1st EMI Processing Fee: ${CurrencyFormatter.format(emi.processingFee)} (paid)',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 5,
              color: color,
              backgroundColor: color.withValues(alpha: 0.15),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  emi.isActive
                      ? 'Limit blocked: ${CurrencyFormatter.format(emi.remainingPrincipalBlocked)}'
                      : 'Completed',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              if (onMarkPaid != null)
                TextButton(
                  onPressed: onMarkPaid,
                  child: const Text('Mark Paid'),
                ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.delete_outline,
                  size: 18,
                  color: AppColors.expense,
                ),
                onPressed: onDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
