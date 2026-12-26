import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/form_helpers.dart';
import '../../accounts/data/accounts_repository.dart';
import '../../accounts/domain/account_model.dart';
import '../../person_ledger/data/person_ledger_repository.dart';
import '../data/trips_repository.dart';
import '../domain/trip_model.dart';
import 'trip_form_screens.dart';

class TripDetailScreen extends ConsumerWidget {
  const TripDetailScreen({super.key, required this.tripId});

  final int tripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(tripDetailProvider(tripId));
    final accounts = ref.watch(accountsProvider).valueOrNull ?? const [];

    return detailAsync.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (err, _) => Scaffold(
        appBar: AppBar(title: const Text('Trip')),
        body: Center(child: Text(friendlyErrorMessage(err))),
      ),
      data: (bundle) {
        if (bundle == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Trip')),
            body: const Center(child: Text('Trip not found.')),
          );
        }

        final settlements = bundle.computeSettlements();
        final memberMap = {for (final m in bundle.members) m.id: m};

        return DefaultTabController(
          length: bundle.trip.isGroupTrip ? 3 : 1,
          child: Scaffold(
            appBar: AppBar(
              title: Text(bundle.trip.name),
              actions: [
                IconButton(
                  tooltip: 'Edit Trip',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => Navigator.of(context, rootNavigator: true).push(
                    MaterialPageRoute<void>(
                      builder: (_) => TripFormScreen(editing: bundle.trip),
                    ),
                  ),
                ),
                if (bundle.trip.isGroupTrip)
                  IconButton(
                    tooltip: 'Add Member',
                    icon: const Icon(Icons.person_add_alt_1_outlined),
                    onPressed: () => _showAddMemberDialog(context, ref, bundle),
                  ),
              ],
              bottom: TabBar(
                tabs: [
                  const Tab(text: 'Expenses'),
                  if (bundle.trip.isGroupTrip) ...[
                    const Tab(text: 'Pool / Advances'),
                    const Tab(text: 'Settlement'),
                  ],
                ],
              ),
            ),
            floatingActionButton: FloatingActionButton.extended(
              onPressed: () => Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute<void>(
                  builder: (_) => TripExpenseFormScreen(
                    bundle: bundle,
                    accounts: accounts,
                  ),
                ),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Add Expense'),
            ),
            body: TabBarView(
              children: [
                _ExpensesTab(bundle: bundle, memberMap: memberMap),
                if (bundle.trip.isGroupTrip) ...[
                  _AdvancesTab(
                    bundle: bundle,
                    memberMap: memberMap,
                    onAddAdvance: () => _showAddAdvanceDialog(
                      context,
                      ref,
                      bundle,
                      accounts,
                    ),
                  ),
                  _SettlementTab(
                    bundle: bundle,
                    settlements: settlements,
                    onCopySummary: () async {
                      final lines = [
                        '${bundle.trip.name} — Total Spent: ${CurrencyFormatter.format(bundle.totalSpent)}',
                        if (settlements.isEmpty)
                          'All settled!'
                        else
                          for (final s in settlements)
                            '• ${s.fromMember.memberName} → ${s.toMember.memberName}: ${CurrencyFormatter.format(s.amount)}',
                      ].join('\n');
                      await Clipboard.setData(ClipboardData(text: lines));
                      if (context.mounted) {
                        showAppSnackBar(context, 'Trip summary copied');
                      }
                    },
                    onSettleTrip: bundle.trip.status == 'settled'
                        ? null
                        : () => _settleTrip(
                              context,
                              ref,
                              bundle,
                              accounts,
                            ),
                    onReopenTrip: bundle.trip.status == 'settled'
                        ? () async {
                            await ref
                                .read(tripsRepositoryProvider)
                                .reopenTrip(bundle.trip.id);
                            ref.invalidate(tripDetailProvider(tripId));
                            ref.invalidate(tripsProvider);
                            if (context.mounted) {
                              showAppSnackBar(context, 'Trip reopened');
                            }
                          }
                        : null,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showAddMemberDialog(
    BuildContext context,
    WidgetRef ref,
    TripDetailBundle bundle,
  ) async {
    final formKey = GlobalKey<FormState>();
    final ctrl = TextEditingController();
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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Add Trip Member',
                  style: Theme.of(ctx)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: ctrl,
                  autofocus: true,
                  decoration: requiredInputDecoration('Member Name'),
                  validator: (v) {
                    final r = validateRequired(v, 'Member name');
                    if (r != null) return r;
                    if (bundle.members.any(
                      (m) =>
                          m.memberName.toLowerCase() == v!.trim().toLowerCase(),
                    )) {
                      return 'Member already in trip';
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
                          setDialogState(() => saving = true);
                          try {
                            await ref.read(tripsRepositoryProvider).addMember(
                                  tripId: bundle.trip.id,
                                  memberName: ctrl.text,
                                );
                            ref.invalidate(tripDetailProvider(tripId));
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (context.mounted) {
                              showAppSnackBar(context, 'Member added');
                            }
                          } catch (e) {
                            setDialogState(() => saving = false);
                            if (context.mounted) {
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
                      : const Text('Add Member'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    Future<void>.delayed(const Duration(milliseconds: 300), ctrl.dispose);
  }

  Future<void> _showEditTripDialog(
    BuildContext context,
    WidgetRef ref,
    TripDetailBundle bundle,
  ) async {
    final trip = bundle.trip;
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: trip.name);
    final destCtrl = TextEditingController(text: trip.destination ?? '');
    final budgetCtrl = TextEditingController(
      text: trip.budget != null ? trip.budget!.toStringAsFixed(0) : '',
    );
    DateTime startDate = trip.startDate;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Edit Trip'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: nameCtrl,
                    autofocus: true,
                    decoration: requiredInputDecoration('Trip Name'),
                    validator: (v) => validateRequired(v, 'Trip name'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: destCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Destination (optional)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: budgetCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [decimalInputFormatter(decimals: 2)],
                    decoration: const InputDecoration(
                      labelText: 'Budget ₹ (optional)',
                    ),
                    validator: (v) => validateNonNegativeNumber(v, 'Budget'),
                  ),
                  const SizedBox(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Start: ${DateFormat('dd MMM yyyy').format(startDate)}',
                    ),
                    trailing: const Icon(Icons.calendar_today),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: startDate,
                        firstDate: DateTime(2020),
                        lastDate:
                            DateTime.now().add(const Duration(days: 365)),
                      );
                      if (picked != null) {
                        setDialogState(() => startDate = picked);
                      }
                    },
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
              onPressed: saving
                  ? null
                  : () async {
                      if (!(formKey.currentState?.validate() ?? false)) return;
                      setDialogState(() => saving = true);
                      await ref.read(tripsRepositoryProvider).updateTrip(
                            trip: trip,
                            name: nameCtrl.text,
                            destination: destCtrl.text,
                            budget: double.tryParse(budgetCtrl.text),
                            startDate: startDate,
                          );
                      ref.invalidate(tripDetailProvider(tripId));
                      ref.invalidate(tripsProvider);
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (context.mounted) {
                        showAppSnackBar(context, 'Trip updated');
                      }
                    },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    Future<void>.delayed(const Duration(milliseconds: 300), () {
      nameCtrl.dispose();
      destCtrl.dispose();
      budgetCtrl.dispose();
    });
  }

  Future<void> _showAddExpenseDialog(
    BuildContext context,
    WidgetRef ref,
    TripDetailBundle bundle,
    List<AccountModel> accounts,
  ) async {
    final formKey = GlobalKey<FormState>();
    final descCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    TripMemberModel paidBy = bundle.members.first;
    int? accountId = accounts.firstOrNull?.id;
    String splitType = 'equal';
    final includedIds = <int>{for (final m in bundle.members) m.id};
    final customCtrls = <int, TextEditingController>{
      for (final m in bundle.members) m.id: TextEditingController(text: '0'),
    };
    bool saving = false;
    String? customSplitError;

    double computeRemainingToAssign() {
      final total = double.tryParse(amountCtrl.text) ?? 0;
      final assigned = customCtrls.values.fold<double>(
        0,
        (sum, c) => sum + (double.tryParse(c.text) ?? 0),
      );
      return total - assigned;
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final remaining = computeRemainingToAssign();
          return AlertDialog(
            title: const Text('Add Trip Expense'),
            content: SingleChildScrollView(
              child: Form(
                key: formKey,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: descCtrl,
                      autofocus: true,
                      textInputAction: TextInputAction.next,
                      decoration: requiredInputDecoration('Description'),
                      validator: (v) => validateRequired(v, 'Description'),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: amountCtrl,
                      textInputAction: TextInputAction.next,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [decimalInputFormatter(decimals: 2)],
                      onChanged: (_) => setDialogState(() {}),
                      decoration: requiredInputDecoration('Amount (₹)'),
                      validator: (v) => validatePositiveNumber(v, 'Amount'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      value: paidBy.id,
                      decoration: requiredInputDecoration('Paid By'),
                      items: [
                        for (final m in bundle.members)
                          DropdownMenuItem(
                            value: m.id,
                            child: Text(m.memberName),
                          ),
                      ],
                      onChanged: (v) {
                        setDialogState(() {
                          paidBy = bundle.members.firstWhere((m) => m.id == v);
                        });
                      },
                    ),
                    if (paidBy.isSelf && accounts.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      DropdownButtonFormField<int>(
                        value: accountId,
                        decoration: requiredInputDecoration('Your Account'),
                        items: [
                          for (final a in accounts)
                            DropdownMenuItem(value: a.id, child: Text(a.name)),
                        ],
                        onChanged: (v) => setDialogState(() => accountId = v),
                      ),
                    ],
                    if (bundle.trip.isGroupTrip) ...[
                      const SizedBox(height: 12),
                      SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(
                            value: 'equal',
                            label: Text('Equal Split'),
                          ),
                          ButtonSegment(value: 'custom', label: Text('Custom')),
                        ],
                        selected: {splitType},
                        onSelectionChanged: (s) =>
                            setDialogState(() => splitType = s.first),
                      ),
                      const SizedBox(height: 8),
                      if (splitType == 'custom') ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            'Remaining to assign: ${CurrencyFormatter.format(remaining)}',
                            style: AppTheme.tabularNumber.copyWith(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: remaining.abs() <= 0.01
                                  ? AppColors.income
                                  : AppColors.expense,
                            ),
                          ),
                        ),
                        if (customSplitError != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Text(
                              customSplitError!,
                              style: const TextStyle(
                                color: AppColors.expense,
                                fontSize: 12,
                              ),
                            ),
                          ),
                      ],
                      for (final m in bundle.members)
                        if (splitType == 'equal')
                          CheckboxListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(m.memberName),
                            value: includedIds.contains(m.id),
                            onChanged: (checked) {
                              setDialogState(() {
                                if (checked == true) {
                                  includedIds.add(m.id);
                                } else if (includedIds.length > 1) {
                                  includedIds.remove(m.id);
                                }
                              });
                            },
                          )
                        else
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: TextFormField(
                              controller: customCtrls[m.id],
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              inputFormatters: [
                                decimalInputFormatter(decimals: 2),
                              ],
                              onChanged: (_) => setDialogState(() {}),
                              decoration: InputDecoration(
                                labelText: '${m.memberName} Share (₹)',
                              ),
                              validator: (v) =>
                                  validateNonNegativeNumber(v, 'Share'),
                            ),
                          ),
                    ],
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
                onPressed: saving
                    ? null
                    : () async {
                        if (!(formKey.currentState?.validate() ?? false)) return;
                        if (bundle.trip.isGroupTrip &&
                            splitType == 'custom' &&
                            remaining.abs() > 0.05) {
                          setDialogState(() {
                            customSplitError =
                                'Custom shares must equal total expense.';
                          });
                          return;
                        }
                        setDialogState(() {
                          customSplitError = null;
                          saving = true;
                        });
                        try {
                          final amount = double.parse(amountCtrl.text.trim());
                          final shares = <int, double>{};
                          if (!bundle.trip.isGroupTrip) {
                            shares[paidBy.id] = amount;
                          } else if (splitType == 'equal') {
                            final perPerson = amount / includedIds.length;
                            for (final id in includedIds) {
                              shares[id] = perPerson;
                            }
                          } else {
                            for (final m in bundle.members) {
                              final val =
                                  double.tryParse(customCtrls[m.id]!.text) ?? 0;
                              if (val > 0) shares[m.id] = val;
                            }
                          }

                          await ref.read(tripsRepositoryProvider).addTripExpense(
                                tripId: bundle.trip.id,
                                paidByMember: paidBy,
                                accountId: paidBy.isSelf ? accountId : null,
                                description: descCtrl.text,
                                amount: amount,
                                splitType: splitType,
                                memberShares: shares,
                                occurredAt: DateTime.now(),
                              );
                          ref.invalidate(accountsProvider);
                          ref.invalidate(tripDetailProvider(tripId));
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (context.mounted) {
                            showAppSnackBar(context, 'Trip expense added');
                          }
                        } catch (e) {
                          setDialogState(() => saving = false);
                          if (context.mounted) {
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
      descCtrl.dispose();
      amountCtrl.dispose();
      for (final c in customCtrls.values) {
        c.dispose();
      }
    });
  }

  Future<void> _showAddAdvanceDialog(
    BuildContext context,
    WidgetRef ref,
    TripDetailBundle bundle,
    List<AccountModel> accounts,
  ) async {
    final formKey = GlobalKey<FormState>();
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    int memberId = bundle.members.first.id;
    int? accountId = accounts.firstOrNull?.id;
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
                    'Record Member Advance / Pool',
                    style: Theme.of(ctx)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<int>(
                    value: memberId,
                    decoration: requiredInputDecoration('Member'),
                    items: [
                      for (final m in bundle.members)
                        DropdownMenuItem(
                          value: m.id,
                          child: Text(m.memberName),
                        ),
                    ],
                    onChanged: (v) => setDialogState(() => memberId = v!),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: amountCtrl,
                    autofocus: true,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [decimalInputFormatter(decimals: 2)],
                    decoration: requiredInputDecoration('Advance (₹)'),
                    validator: (v) => validatePositiveNumber(v, 'Advance'),
                  ),
                  if (accounts.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      value: accountId,
                      decoration: const InputDecoration(
                        labelText: 'Received Into Account (optional)',
                      ),
                      items: [
                        for (final a in accounts)
                          DropdownMenuItem(value: a.id, child: Text(a.name)),
                      ],
                      onChanged: (v) => setDialogState(() => accountId = v),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: noteCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Note (optional)'),
                  ),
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
                              final amount =
                                  double.parse(amountCtrl.text.trim());
                              await ref
                                  .read(tripsRepositoryProvider)
                                  .addAdvance(
                                    tripId: bundle.trip.id,
                                    memberId: memberId,
                                    receivedIntoAccountId: accountId,
                                    amount: amount,
                                    note: noteCtrl.text,
                                  );
                              ref.invalidate(accountsProvider);
                              ref.invalidate(tripDetailProvider(tripId));
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (context.mounted) {
                                showAppSnackBar(context, 'Advance recorded');
                              }
                            } catch (e) {
                              setDialogState(() => saving = false);
                              if (context.mounted) {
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
                        : const Text('Save Advance'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    Future<void>.delayed(const Duration(milliseconds: 300), () {
      amountCtrl.dispose();
      noteCtrl.dispose();
    });
  }

  Future<void> _settleTrip(
    BuildContext context,
    WidgetRef ref,
    TripDetailBundle bundle,
    List<AccountModel> accounts,
  ) async {
    bool exportToLedger = true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Mark Trip Settled'),
          content: CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Export unpaid balances to People Ledger',
            ),
            value: exportToLedger,
            onChanged: (v) => setDialogState(() => exportToLedger = v ?? true),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Confirm Settle'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true) return;

    await ref.read(tripsRepositoryProvider).markTripSettled(
          bundle: bundle,
          exportUnpaidToPersonLedger: exportToLedger,
          defaultAccountId: accounts.firstOrNull?.id,
        );
    ref.invalidate(tripDetailProvider(tripId));
    ref.invalidate(tripsProvider);
    ref.invalidate(personLedgersProvider);
    if (context.mounted) showAppSnackBar(context, 'Trip marked settled');
  }
}

class _ExpensesTab extends StatelessWidget {
  const _ExpensesTab({
    required this.bundle,
    required this.memberMap,
  });

  final TripDetailBundle bundle;
  final Map<int, TripMemberModel> memberMap;

  @override
  Widget build(BuildContext context) {
    final budget = bundle.trip.budget;
    final ratio = (budget != null && budget > 0)
        ? (bundle.totalSpent / budget)
        : 0.0;
    final budgetColor = ratio > 1.0
        ? AppColors.expense
        : (ratio >= 0.8 ? AppColors.safekeeping : AppColors.primary);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Total Trip Spent: ${CurrencyFormatter.format(bundle.totalSpent)}',
                  style: AppTheme.tabularNumber.copyWith(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (budget != null && budget > 0) ...[
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: ratio.clamp(0.0, 1.0),
                    color: budgetColor,
                    backgroundColor: budgetColor.withValues(alpha: 0.14),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Budget: ${CurrencyFormatter.format(budget)} (${(ratio * 100).toStringAsFixed(0)}%)',
                    style: TextStyle(color: budgetColor, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (bundle.expenses.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: Text('No trip expenses logged yet.')),
          )
        else
          for (final e in bundle.expenses)
            Card(
              child: ListTile(
                title: Text(e.description),
                subtitle: Text(
                  'Paid by ${memberMap[e.paidByMemberId]?.memberName ?? 'Member'}'
                  ' • ${DateFormat('dd MMM').format(e.occurredAt)}',
                ),
                trailing: Text(
                  CurrencyFormatter.format(e.amount),
                  style: AppTheme.tabularNumber
                      .copyWith(fontWeight: FontWeight.bold),
                ),
              ),
            ),
      ],
    );
  }
}

class _AdvancesTab extends StatelessWidget {
  const _AdvancesTab({
    required this.bundle,
    required this.memberMap,
    required this.onAddAdvance,
  });

  final TripDetailBundle bundle;
  final Map<int, TripMemberModel> memberMap;
  final VoidCallback onAddAdvance;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
      children: [
        OutlinedButton.icon(
          onPressed: onAddAdvance,
          icon: const Icon(Icons.savings_outlined),
          label: const Text('Add Member Advance / Pool Contribution'),
        ),
        const SizedBox(height: 12),
        if (bundle.advances.isEmpty)
          const Center(child: Text('No advance pool contributions yet.'))
        else
          for (final adv in bundle.advances)
            Card(
              child: ListTile(
                title: Text(memberMap[adv.memberId]?.memberName ?? 'Member'),
                subtitle: Text(
                  DateFormat('dd MMM yyyy').format(adv.receivedAt),
                ),
                trailing: Text(
                  CurrencyFormatter.format(adv.amount),
                  style: AppTheme.tabularNumber.copyWith(
                    color: AppColors.income,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
      ],
    );
  }
}

class _SettlementTab extends StatelessWidget {
  const _SettlementTab({
    required this.bundle,
    required this.settlements,
    required this.onCopySummary,
    this.onSettleTrip,
    this.onReopenTrip,
  });

  final TripDetailBundle bundle;
  final List<SettlementTransfer> settlements;
  final VoidCallback onCopySummary;
  final VoidCallback? onSettleTrip;
  final VoidCallback? onReopenTrip;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
      children: [
        OutlinedButton.icon(
          onPressed: onCopySummary,
          icon: const Icon(Icons.copy_outlined),
          label: const Text('Copy Summary for Group'),
        ),
        const SizedBox(height: 10),
        if (settlements.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('Everyone is settled up!'),
            ),
          )
        else
          for (final s in settlements)
            Card(
              child: ListTile(
                leading: const Icon(Icons.compare_arrows),
                title: Text('${s.fromMember.memberName} → ${s.toMember.memberName}'),
                trailing: Text(
                  CurrencyFormatter.format(s.amount),
                  style: AppTheme.tabularNumber.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.safekeeping,
                  ),
                ),
              ),
            ),
        const SizedBox(height: 16),
        if (onSettleTrip != null)
          FilledButton.icon(
            onPressed: onSettleTrip,
            icon: const Icon(Icons.check_circle_outline),
            label: const Text('Mark Trip Settled'),
          )
        else ...[
          const Center(child: Chip(label: Text('Trip Settled'))),
          if (onReopenTrip != null)
            TextButton.icon(
              onPressed: onReopenTrip,
              icon: const Icon(Icons.lock_open_outlined),
              label: const Text('Reopen Trip'),
            ),
        ],
      ],
    );
  }
}
