import  'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/form_helpers.dart';
import '../../../core/widgets/app_filter_chips.dart';
import '../../accounts/data/accounts_repository.dart';
import '../../accounts/domain/account_model.dart';
import '../data/person_ledger_repository.dart';
import '../domain/person_ledger_model.dart';
import 'person_ledger_form_screen.dart';

class PersonLedgerScreen extends ConsumerStatefulWidget {
  const PersonLedgerScreen({super.key});

  @override
  ConsumerState<PersonLedgerScreen> createState() => _PersonLedgerScreenState();
}

class _PersonLedgerScreenState extends ConsumerState<PersonLedgerScreen> {
  final _searchCtrl = TextEditingController();
  String _directionFilter = 'holding_for_them';
  bool _showSettled = false;
  String _searchQuery = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(accountsProvider);
    ref.invalidate(personLedgersProvider);
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider).valueOrNull ?? const [];
    final ledgersAsync = ref.watch(personLedgersProvider);

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('People Ledger'),
          actions: [
            FilterChip(
              label: const Text('Show Settled'),
              selected: _showSettled,
              onSelected: (v) => setState(() => _showSettled = v),
            ),
            const SizedBox(width: 12),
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
                      builder: (_) => PersonLedgerFormScreen(
                        accounts: accounts,
                        initialDirection: _directionFilter,
                      ),
                    ),
                  ),
          icon: const Icon(Icons.add),
          label: const Text('New Entry'),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              child: TextField(
                controller: _searchCtrl,
                decoration: InputDecoration(
                  hintText: 'Search by person name or note...',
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
              padding: const EdgeInsets.fromLTRB(0, 4, 0, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: AppFilterChips<String>(
                  selected: _directionFilter,
                  onSelected: (v) => setState(() => _directionFilter = v),
                  options: const [
                    AppFilterChipOption(
                      value: 'holding_for_them',
                      label: 'To Pay',
                      icon: Icons.south_west,
                    ),
                    AppFilterChipOption(
                      value: 'lent_to_them',
                      label: 'To Receive',
                      icon: Icons.north_east,
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: ledgersAsync.when(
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
                  final filtered = items.where((item) {
                    if (item.direction != _directionFilter) return false;
                    if (!_showSettled && item.status == 'settled') return false;
                    if (q.isNotEmpty) {
                      return item.personName.toLowerCase().contains(q) ||
                          (item.note ?? '').toLowerCase().contains(q);
                    }
                    return true;
                  }).toList();

                  if (filtered.isEmpty) {
                    return RefreshIndicator(
                      onRefresh: _refresh,
                      child: ListView(
                        children: [
                          const SizedBox(height: 80),
                          Center(
                            child: Text(
                              _directionFilter == 'holding_for_them'
                                  ? 'No money you need to return.'
                                  : 'No money to receive from anyone.',
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  return RefreshIndicator(
                    onRefresh: _refresh,
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final ledger = filtered[index];
                        return _LedgerCard(
                          ledger: ledger,
                          accounts: accounts,
                          onSettle:
                              ledger.status == 'settled' || accounts.isEmpty
                                  ? null
                                  : () => _showSettleDialog(
                                        context,
                                        ledger,
                                        accounts,
                                      ),
                          onEdit: () => Navigator.of(context, rootNavigator: true).push(
                            MaterialPageRoute<void>(
                              builder: (_) => PersonLedgerFormScreen(
                                accounts: accounts,
                                initialDirection: ledger.direction,
                                editing: ledger,
                              ),
                            ),
                          ),
                          onCopyReminder: () async {
                            final msg = ledger.isHoldingForThem
                                ? 'Hi ${ledger.personName}, I am holding ${CurrencyFormatter.format(ledger.remainingAmount)} for you.'
                                : 'Hi ${ledger.personName}, gentle reminder for ${CurrencyFormatter.format(ledger.remainingAmount)} pending.';
                            await Clipboard.setData(ClipboardData(text: msg));
                            if (context.mounted) {
                              showAppSnackBar(
                                context,
                                'Reminder copied to clipboard',
                              );
                            }
                          },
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

  Future<void> _showCreateLedgerDialog(
    BuildContext context,
    List<AccountModel> accounts,
  ) async {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    String direction = _directionFilter;
    int accountId = accounts.first.id;
    DateTime? dueDate;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('New Person Ledger Entry'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(
                        value: 'holding_for_them',
                        label: Text('Safekeeping'),
                      ),
                      ButtonSegment(
                        value: 'lent_to_them',
                        label: Text('Lent'),
                      ),
                    ],
                    selected: {direction},
                    onSelectionChanged: (s) =>
                        setDialogState(() => direction = s.first),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: nameCtrl,
                    autofocus: true,
                    textInputAction: TextInputAction.next,
                    decoration: requiredInputDecoration('Person Name'),
                    validator: (v) => validateRequired(v, 'Person name'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: phoneCtrl,
                    textInputAction: TextInputAction.next,
                    keyboardType: TextInputType.phone,
                    decoration:
                        const InputDecoration(labelText: 'Phone (optional)'),
                    validator: validatePhoneOptional,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: amountCtrl,
                    textInputAction: TextInputAction.next,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [decimalInputFormatter(decimals: 2)],
                    decoration: requiredInputDecoration('Amount (₹)'),
                    validator: (v) => validatePositiveNumber(v, 'Amount'),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    value: accountId,
                    decoration: requiredInputDecoration(
                      direction == 'holding_for_them'
                          ? 'Received Into Account'
                          : 'Paid From Account',
                    ),
                    items: [
                      for (final a in accounts)
                        DropdownMenuItem(value: a.id, child: Text(a.name)),
                    ],
                    onChanged: (v) => setDialogState(() => accountId = v!),
                  ),
                  const SizedBox(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      dueDate == null
                          ? 'Return Date (optional)'
                          : 'Return Date: ${DateFormat('dd MMM yyyy').format(dueDate!)}',
                    ),
                    trailing: const Icon(Icons.calendar_today),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate:
                            DateTime.now().add(const Duration(days: 7)),
                        firstDate:
                            DateTime.now().subtract(const Duration(days: 365)),
                        lastDate:
                            DateTime.now().add(const Duration(days: 3650)),
                      );
                      if (picked != null) {
                        setDialogState(() => dueDate = picked);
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
              onPressed: saving
                  ? null
                  : () async {
                      if (!(formKey.currentState?.validate() ?? false)) return;
                      setDialogState(() => saving = true);
                      try {
                        final amount = double.parse(amountCtrl.text.trim());
                        await ref
                            .read(personLedgerRepositoryProvider)
                            .createLedger(
                              personName: nameCtrl.text,
                              phone: phoneCtrl.text,
                              direction: direction,
                              principalAmount: amount,
                              accountId: accountId,
                              occurredAt: DateTime.now(),
                              dueDate: dueDate,
                              note: noteCtrl.text,
                            );
                        ref.invalidate(accountsProvider);
                        ref.invalidate(personLedgersProvider);
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          showAppSnackBar(context, 'Ledger entry saved');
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
        ),
      ),
    );

    Future<void>.delayed(const Duration(milliseconds: 300), () {
      nameCtrl.dispose();
      phoneCtrl.dispose();
      amountCtrl.dispose();
      noteCtrl.dispose();
    });
  }

  Future<void> _showSettleDialog(
    BuildContext context,
    PersonLedgerModel ledger,
    List<AccountModel> accounts,
  ) async {
    final formKey = GlobalKey<FormState>();
    final amountCtrl = TextEditingController(
      text: ledger.remainingAmount.toStringAsFixed(2),
    );
    final noteCtrl = TextEditingController();
    int accountId = accounts.any((a) => a.id == ledger.accountId)
        ? ledger.accountId
        : accounts.first.id;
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
                    ledger.isHoldingForThem
                        ? 'Return to ${ledger.personName}'
                        : 'Received from ${ledger.personName}',
                    style: Theme.of(ctx)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Remaining: ${CurrencyFormatter.format(ledger.remainingAmount)}',
                        style: AppTheme.tabularNumber,
                      ),
                      ActionChip(
                        label: const Text('Max'),
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          setDialogState(() {
                            amountCtrl.text =
                                ledger.remainingAmount.toStringAsFixed(2);
                            amountCtrl.selection = TextSelection.collapsed(
                              offset: amountCtrl.text.length,
                            );
                          });
                          formKey.currentState?.validate();
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: amountCtrl,
                    autofocus: true,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [decimalInputFormatter(decimals: 2)],
                    decoration: requiredInputDecoration('Amount (₹)'),
                    validator: (v) => validateMaxAmount(
                      v,
                      ledger.remainingAmount,
                      'Settlement amount',
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    value: accountId,
                    decoration: requiredInputDecoration('Account'),
                    items: [
                      for (final a in accounts)
                        DropdownMenuItem(value: a.id, child: Text(a.name)),
                    ],
                    onChanged: (v) => setDialogState(() => accountId = v!),
                  ),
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
                                  .read(personLedgerRepositoryProvider)
                                  .recordSettlement(
                                    ledger: ledger,
                                    accountId: accountId,
                                    amount: amount,
                                    note: noteCtrl.text,
                                  );
                              ref.invalidate(accountsProvider);
                              ref.invalidate(personLedgersProvider);
                              ref.invalidate(
                                personLedgerPaymentsProvider(ledger.id),
                              );
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (mounted) {
                                showAppSnackBar(
                                  context,
                                  'Settlement recorded',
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
                        : const Text('Record Settlement'),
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

  Future<void> _showEditLedgerDialog(
    BuildContext context,
    PersonLedgerModel ledger,
  ) async {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: ledger.personName);
    final phoneCtrl = TextEditingController(text: ledger.phone ?? '');
    final noteCtrl = TextEditingController(text: ledger.note ?? '');
    DateTime? dueDate = ledger.dueDate;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Edit Ledger Entry'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: nameCtrl,
                    autofocus: true,
                    decoration: requiredInputDecoration('Person Name'),
                    validator: (v) => validateRequired(v, 'Person name'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration:
                        const InputDecoration(labelText: 'Phone (optional)'),
                    validator: validatePhoneOptional,
                  ),
                  const SizedBox(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      dueDate == null
                          ? 'Return Date (optional)'
                          : 'Return Date: ${DateFormat('dd MMM yyyy').format(dueDate!)}',
                    ),
                    trailing: const Icon(Icons.calendar_today),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate:
                            dueDate ?? DateTime.now().add(const Duration(days: 7)),
                        firstDate:
                            DateTime.now().subtract(const Duration(days: 365)),
                        lastDate:
                            DateTime.now().add(const Duration(days: 3650)),
                      );
                      if (picked != null) {
                        setDialogState(() => dueDate = picked);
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
              onPressed: saving
                  ? null
                  : () async {
                      if (!(formKey.currentState?.validate() ?? false)) return;
                      setDialogState(() => saving = true);
                      try {
                        await ref
                            .read(personLedgerRepositoryProvider)
                            .updateLedger(
                              ledger: ledger,
                              personName: nameCtrl.text,
                              direction: ledger.direction,
                              principalAmount: ledger.principalAmount,
                              accountId: ledger.accountId,
                              phone: phoneCtrl.text,
                              occurredAt: ledger.occurredAt,
                              dueDate: dueDate,
                              note: noteCtrl.text,
                            );
                        ref.invalidate(personLedgersProvider);
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) showAppSnackBar(context, 'Entry updated');
                      } catch (e) {
                        setDialogState(() => saving = false);
                        if (mounted) {
                          showAppSnackBar(context, friendlyErrorMessage(e), isError: true);
                        }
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
      phoneCtrl.dispose();
      noteCtrl.dispose();
    });
  }
}

class _LedgerCard extends ConsumerWidget {
  const _LedgerCard({
    required this.ledger,
    required this.accounts,
    this.onSettle,
    required this.onEdit,
    required this.onCopyReminder,
  });

  final PersonLedgerModel ledger;
  final List<AccountModel> accounts;
  final VoidCallback? onSettle;
  final VoidCallback onEdit;
  final VoidCallback onCopyReminder;

  Future<void> _showAddTopUpSheet(
    BuildContext context,
    WidgetRef ref,
  ) async {
    if (accounts.isEmpty) return;
    final formKey = GlobalKey<FormState>();
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final hasAcct = accounts.any((a) => a.id == ledger.accountId);
    int accountId = hasAcct ? ledger.accountId : accounts.first.id;
    DateTime paidAt = DateTime.now();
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
                    ledger.isHoldingForThem
                        ? 'Add More (Taken Again)'
                        : 'Add More (Given Again)',
                    style: Theme.of(ctx)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: amountCtrl,
                    autofocus: true,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [decimalInputFormatter(decimals: 2)],
                    decoration: requiredInputDecoration('Amount (₹)'),
                    validator: (v) => validatePositiveNumber(v, 'Amount'),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    value: accountId,
                    decoration: requiredInputDecoration(
                      ledger.isHoldingForThem
                          ? 'Received Into Account'
                          : 'Paid From Account',
                    ),
                    items: [
                      for (final a in accounts)
                        DropdownMenuItem(value: a.id, child: Text(a.name)),
                    ],
                    onChanged: (v) => setSheetState(() => accountId = v!),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.event_outlined),
                      title: const Text('Date'),
                      subtitle: Text(DateFormat('dd MMM yyyy').format(paidAt)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: paidAt,
                          firstDate: DateTime(2020),
                          lastDate: DateTime.now(),
                        );
                        if (picked != null) {
                          setSheetState(() => paidAt = picked);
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
                                    .read(personLedgerRepositoryProvider)
                                    .addTopUp(
                                      ledger: ledger,
                                      accountId: accountId,
                                      amount:
                                          double.parse(amountCtrl.text.trim()),
                                      paidAt: paidAt,
                                      note: noteCtrl.text,
                                    );
                                ref.invalidate(accountsProvider);
                                ref.invalidate(personLedgersProvider);
                                ref.invalidate(
                                  personLedgerPaymentsProvider(ledger.id),
                                );
                                if (ctx.mounted) Navigator.pop(ctx);
                                if (context.mounted) {
                                  showAppSnackBar(
                                    context,
                                    'Added to ${ledger.personName}',
                                  );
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
                          : const Text('Add Amount'),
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
      amountCtrl.dispose();
      noteCtrl.dispose();
    });
  }

  Future<void> _showEditPaymentSheet(
    BuildContext context,
    WidgetRef ref,
    PersonLedgerPaymentModel payment,
  ) async {
    if (accounts.isEmpty) return;
    final formKey = GlobalKey<FormState>();
    final amountCtrl = TextEditingController(
      text: payment.amount == payment.amount.roundToDouble()
          ? payment.amount.toStringAsFixed(0)
          : payment.amount.toStringAsFixed(2),
    );
    final noteCtrl = TextEditingController(text: payment.note ?? '');
    final hasAcct = accounts.any((a) => a.id == payment.accountId);
    int accountId = hasAcct ? payment.accountId : accounts.first.id;
    DateTime paidAt = payment.paidAt;
    bool saving = false;

    final maxAllowed = ledger.remainingAmount + payment.amount;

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
                    payment.isTopUp
                        ? (ledger.isHoldingForThem
                            ? 'Edit Taken Again'
                            : 'Edit Given Again')
                        : (ledger.isHoldingForThem
                            ? 'Edit Already Given Payment'
                            : 'Edit Already Received Payment'),
                    style: Theme.of(ctx)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: amountCtrl,
                    autofocus: true,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [decimalInputFormatter(decimals: 2)],
                    decoration: requiredInputDecoration('Amount (₹)'),
                    validator: (v) => payment.isTopUp
                        ? validatePositiveNumber(v, 'Amount')
                        : validateMaxAmount(v, maxAllowed, 'Amount'),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    value: accountId,
                    decoration: requiredInputDecoration('Account'),
                    items: [
                      for (final a in accounts)
                        DropdownMenuItem(value: a.id, child: Text(a.name)),
                    ],
                    onChanged: (v) => setSheetState(() => accountId = v!),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.event_outlined),
                      title: const Text('Payment Date'),
                      subtitle: Text(DateFormat('dd MMM yyyy').format(paidAt)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: paidAt,
                          firstDate: DateTime(2020),
                          lastDate: DateTime.now(),
                        );
                        if (picked != null) {
                          setSheetState(() => paidAt = picked);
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
                                    .read(personLedgerRepositoryProvider)
                                    .updatePayment(
                                      ledger: ledger,
                                      payment: payment,
                                      accountId: accountId,
                                      amount:
                                          double.parse(amountCtrl.text.trim()),
                                      paidAt: paidAt,
                                      note: noteCtrl.text,
                                    );
                                ref.invalidate(accountsProvider);
                                ref.invalidate(personLedgersProvider);
                                ref.invalidate(
                                  personLedgerPaymentsProvider(ledger.id),
                                );
                                if (ctx.mounted) Navigator.pop(ctx);
                                if (context.mounted) {
                                  showAppSnackBar(context, 'Payment updated');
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
                          : const Text('Save Changes'),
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
      amountCtrl.dispose();
      noteCtrl.dispose();
    });
  }

  Future<void> _confirmDeletePayment(
    BuildContext context,
    WidgetRef ref,
    PersonLedgerPaymentModel payment,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Payment?'),
        content: Text(
          'Remove ${CurrencyFormatter.format(payment.amount)} payment and reverse account balance?',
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
      await ref.read(personLedgerRepositoryProvider).deletePayment(
            ledger: ledger,
            payment: payment,
          );
      ref.invalidate(accountsProvider);
      ref.invalidate(personLedgersProvider);
      ref.invalidate(personLedgerPaymentsProvider(ledger.id));
      if (context.mounted) showAppSnackBar(context, 'Payment deleted');
    } catch (e) {
      if (context.mounted) {
        showAppSnackBar(context, friendlyErrorMessage(e), isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color =
        ledger.isHoldingForThem ? AppColors.safekeeping : AppColors.lending;
    final progress = ledger.principalAmount > 0
        ? (ledger.settledAmount / ledger.principalAmount).clamp(0.0, 1.0)
        : 0.0;
    final isOverdue = ledger.status != 'settled' &&
        ledger.dueDate != null &&
        ledger.dueDate!.isBefore(DateTime.now());
    final payments =
        ref.watch(personLedgerPaymentsProvider(ledger.id)).valueOrNull ??
            const [];

    return Card(
      child: ExpansionTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.12),
          child: Text(
            ledger.personName.substring(0, 1).toUpperCase(),
            style: TextStyle(color: color, fontWeight: FontWeight.bold),
          ),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                ledger.personName,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            if (isOverdue)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.expense.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'OVERDUE',
                  style: TextStyle(
                    color: AppColors.expense,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Total: ${CurrencyFormatter.format(ledger.principalAmount)}'
              ' • Remaining: ${CurrencyFormatter.format(ledger.remainingAmount)}',
              style: AppTheme.tabularNumber.copyWith(fontSize: 12),
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 5,
                color: color,
                backgroundColor: color.withValues(alpha: 0.14),
              ),
            ),
            if (ledger.dueDate != null || ledger.note != null) ...[
              const SizedBox(height: 4),
              Text(
                [
                  if (ledger.dueDate != null)
                    'Due ${DateFormat('dd MMM').format(ledger.dueDate!)}',
                  if (ledger.note != null) ledger.note!,
                ].join(' • '),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (onSettle != null)
              FilledButton.tonal(
                onPressed: onSettle,
                child: Text(ledger.isHoldingForThem ? 'Return' : 'Receive'),
              )
            else
              Chip(
                label: const Text(
                  'Settled',
                  style: TextStyle(
                    color: AppColors.income,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
                side: BorderSide(color: AppColors.income.withValues(alpha: 0.4)),
                backgroundColor: AppColors.income.withValues(alpha: 0.14),
              ),
            const SizedBox(width: 4),
            const Icon(Icons.expand_more, size: 20),
          ],
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        children: [
          Wrap(
            spacing: 4,
            children: [
              TextButton.icon(
                onPressed: accounts.isEmpty
                    ? null
                    : () => _showAddTopUpSheet(context, ref),
                icon: const Icon(Icons.add_circle_outline, size: 16),
                label: const Text('Add More'),
              ),
              TextButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Edit'),
              ),
              TextButton.icon(
                onPressed: onCopyReminder,
                icon: const Icon(Icons.copy_outlined, size: 16),
                label: const Text('Copy Reminder'),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.expense,
                ),
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Delete Entry?'),
                      content: Text(
                        'Delete "${ledger.personName}" (${CurrencyFormatter.format(ledger.principalAmount)}) and reverse all linked account balance changes?',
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
                    await ref
                        .read(personLedgerRepositoryProvider)
                        .deleteLedger(ledger);
                    ref.invalidate(accountsProvider);
                    ref.invalidate(personLedgersProvider);
                    ref.invalidate(personLedgerPaymentsProvider(ledger.id));
                    if (context.mounted) {
                      showAppSnackBar(context, 'Entry deleted');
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
                icon: const Icon(Icons.delete_outline, size: 16),
                label: const Text('Delete'),
              ),
            ],
          ),
          if (payments.isNotEmpty) ...[
            const Divider(),
            for (final p in payments)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  radius: 14,
                  backgroundColor: (p.isTopUp
                          ? AppColors.safekeeping
                          : AppColors.income)
                      .withValues(alpha: 0.14),
                  child: Icon(
                    p.isTopUp ? Icons.add : Icons.check,
                    size: 14,
                    color: p.isTopUp
                        ? AppColors.safekeeping
                        : AppColors.income,
                  ),
                ),
                title: Text(
                  p.isTopUp
                      ? '${ledger.isHoldingForThem ? 'Taken Again' : 'Given Again'} • ${CurrencyFormatter.format(p.amount)}'
                      : '${ledger.isHoldingForThem ? 'Already Given' : 'Already Received'} • ${CurrencyFormatter.format(p.amount)}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  [
                    DateFormat('dd MMM yyyy').format(p.paidAt),
                    if (p.note != null && p.note!.isNotEmpty) p.note!,
                  ].join(' • '),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Edit payment',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      onPressed: () =>
                          _showEditPaymentSheet(context, ref, p),
                    ),
                    IconButton(
                      tooltip: 'Delete payment',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(
                        Icons.delete_outline,
                        size: 18,
                        color: AppColors.expense,
                      ),
                      onPressed: () =>
                          _confirmDeletePayment(context, ref, p),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
