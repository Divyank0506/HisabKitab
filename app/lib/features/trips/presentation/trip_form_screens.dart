import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/form_helpers.dart';
import '../../accounts/data/accounts_repository.dart';
import '../../accounts/domain/account_model.dart';
import '../data/trips_repository.dart';
import '../domain/trip_model.dart';

class TripFormScreen extends ConsumerStatefulWidget {
  const TripFormScreen({super.key, this.editing});

  final TripModel? editing;

  @override
  ConsumerState<TripFormScreen> createState() => _TripFormScreenState();
}

class _TripFormScreenState extends ConsumerState<TripFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _destCtrl;
  late final TextEditingController _budgetCtrl;
  final _membersCtrl = TextEditingController();

  bool _isGroup = true;
  late DateTime _startDate;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final t = widget.editing;
    _nameCtrl = TextEditingController(text: t?.name ?? '');
    _destCtrl = TextEditingController(text: t?.destination ?? '');
    _budgetCtrl = TextEditingController(
      text: t?.budget != null ? t!.budget!.toStringAsFixed(0) : '',
    );
    _isGroup = t?.isGroupTrip ?? true;
    _startDate = t?.startDate ?? DateTime.now();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _destCtrl.dispose();
    _budgetCtrl.dispose();
    _membersCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      final repo = ref.read(tripsRepositoryProvider);
      if (widget.editing == null) {
        final memberNames = _isGroup
            ? _membersCtrl.text
                .split(',')
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .toList()
            : const <String>[];
        await repo.createTrip(
          name: _nameCtrl.text,
          destination: _destCtrl.text,
          startDate: _startDate,
          isGroupTrip: _isGroup,
          budget: double.tryParse(_budgetCtrl.text),
          otherMemberNames: memberNames,
        );
      } else {
        await repo.updateTrip(
          trip: widget.editing!,
          name: _nameCtrl.text,
          destination: _destCtrl.text,
          budget: double.tryParse(_budgetCtrl.text),
          startDate: _startDate,
        );
        ref.invalidate(tripDetailProvider(widget.editing!.id));
      }
      ref.invalidate(tripsProvider);
      if (mounted) {
        showAppSnackBar(
          context,
          widget.editing == null ? 'Trip created' : 'Trip updated',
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

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.editing != null;

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        appBar: AppBar(title: Text(isEdit ? 'Edit Trip' : 'Create Trip')),
        body: Form(
          key: _formKey,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              TextFormField(
                controller: _nameCtrl,
                autofocus: !isEdit,
                textInputAction: TextInputAction.next,
                decoration: requiredInputDecoration('Trip Name'),
                validator: (v) => validateRequired(v, 'Trip name'),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _destCtrl,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Destination (optional)',
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _budgetCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [decimalInputFormatter(decimals: 2)],
                decoration: const InputDecoration(
                  labelText: 'Budget ₹ (optional)',
                ),
                validator: (v) => validateNonNegativeNumber(v, 'Budget'),
              ),
              if (!isEdit) ...[
                const SizedBox(height: 12),
                Card(
                  child: SwitchListTile(
                    title: const Text('Group Trip (Split Expenses)'),
                    value: _isGroup,
                    onChanged: (v) => setState(() => _isGroup = v),
                  ),
                ),
                if (_isGroup) ...[
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _membersCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Other Members (comma separated)',
                      hintText: 'e.g. Rahul, Priya, Amit',
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 16),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.calendar_today_outlined),
                  title: const Text('Start Date'),
                  subtitle: Text(DateFormat('dd MMM yyyy').format(_startDate)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _startDate,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                    );
                    if (picked != null) {
                      setState(() => _startDate = picked);
                    }
                  },
                ),
              ),
              const SizedBox(height: 28),
              SizedBox(
                height: 50,
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(isEdit ? 'Save Changes' : 'Create Trip'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class TripExpenseFormScreen extends ConsumerStatefulWidget {
  const TripExpenseFormScreen({
    super.key,
    required this.bundle,
    required this.accounts,
  });

  final TripDetailBundle bundle;
  final List<AccountModel> accounts;

  @override
  ConsumerState<TripExpenseFormScreen> createState() =>
      _TripExpenseFormScreenState();
}

class _TripExpenseFormScreenState extends ConsumerState<TripExpenseFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _descCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();

  late TripMemberModel _paidBy;
  int? _accountId;
  String _splitType = 'equal';
  late final Set<int> _includedIds;
  late final Map<int, TextEditingController> _customCtrls;
  bool _saving = false;
  String? _customSplitError;

  @override
  void initState() {
    super.initState();
    _paidBy = widget.bundle.members.first;
    _accountId = widget.accounts.firstOrNull?.id;
    _includedIds = {for (final m in widget.bundle.members) m.id};
    _customCtrls = {
      for (final m in widget.bundle.members)
        m.id: TextEditingController(text: '0'),
    };
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _amountCtrl.dispose();
    for (final c in _customCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  double get _remaining {
    final total = double.tryParse(_amountCtrl.text) ?? 0;
    final assigned = _customCtrls.values.fold<double>(
      0,
      (sum, c) => sum + (double.tryParse(c.text) ?? 0),
    );
    return total - assigned;
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (widget.bundle.trip.isGroupTrip &&
        _splitType == 'custom' &&
        _remaining.abs() > 0.05) {
      setState(() {
        _customSplitError = 'Custom shares must equal total expense.';
      });
      return;
    }

    setState(() {
      _customSplitError = null;
      _saving = true;
    });

    try {
      final amount = double.parse(_amountCtrl.text.trim());
      final shares = <int, double>{};
      if (!widget.bundle.trip.isGroupTrip) {
        shares[_paidBy.id] = amount;
      } else if (_splitType == 'equal') {
        final perPerson = amount / _includedIds.length;
        for (final id in _includedIds) {
          shares[id] = perPerson;
        }
      } else {
        for (final m in widget.bundle.members) {
          final val = double.tryParse(_customCtrls[m.id]!.text) ?? 0;
          if (val > 0) shares[m.id] = val;
        }
      }

      await ref.read(tripsRepositoryProvider).addTripExpense(
            tripId: widget.bundle.trip.id,
            paidByMember: _paidBy,
            accountId: _paidBy.isSelf ? _accountId : null,
            description: _descCtrl.text,
            amount: amount,
            splitType: _splitType,
            memberShares: shares,
            occurredAt: DateTime.now(),
          );
      ref.invalidate(accountsProvider);
      ref.invalidate(tripDetailProvider(widget.bundle.trip.id));
      if (mounted) {
        showAppSnackBar(context, 'Trip expense added');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showAppSnackBar(context, friendlyErrorMessage(e), isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bundle = widget.bundle;
    final remaining = _remaining;

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        appBar: AppBar(title: const Text('Add Trip Expense')),
        body: Form(
          key: _formKey,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              TextFormField(
                controller: _descCtrl,
                autofocus: true,
                textInputAction: TextInputAction.next,
                decoration: requiredInputDecoration('Description'),
                validator: (v) => validateRequired(v, 'Description'),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _amountCtrl,
                textInputAction: TextInputAction.next,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [decimalInputFormatter(decimals: 2)],
                onChanged: (_) => setState(() {}),
                decoration: requiredInputDecoration('Amount (₹)'),
                validator: (v) => validatePositiveNumber(v, 'Amount'),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(
                value: _paidBy.id,
                decoration: requiredInputDecoration('Paid By'),
                items: [
                  for (final m in bundle.members)
                    DropdownMenuItem(value: m.id, child: Text(m.memberName)),
                ],
                onChanged: (v) {
                  setState(() {
                    _paidBy = bundle.members.firstWhere((m) => m.id == v);
                  });
                },
              ),
              if (_paidBy.isSelf && widget.accounts.isNotEmpty) ...[
                const SizedBox(height: 16),
                DropdownButtonFormField<int>(
                  value: _accountId,
                  decoration: requiredInputDecoration('Your Account'),
                  items: [
                    for (final a in widget.accounts)
                      DropdownMenuItem(value: a.id, child: Text(a.name)),
                  ],
                  onChanged: (v) => setState(() => _accountId = v),
                ),
              ],
              if (bundle.trip.isGroupTrip) ...[
                const SizedBox(height: 20),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'equal', label: Text('Equal Split')),
                    ButtonSegment(value: 'custom', label: Text('Custom Split')),
                  ],
                  selected: {_splitType},
                  onSelectionChanged: (s) =>
                      setState(() => _splitType = s.first),
                ),
                const SizedBox(height: 12),
                if (_splitType == 'custom') ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: (remaining.abs() <= 0.01
                              ? AppColors.income
                              : AppColors.expense)
                          .withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Remaining to assign: ${CurrencyFormatter.format(remaining)}',
                      style: AppTheme.tabularNumber.copyWith(
                        fontWeight: FontWeight.w700,
                        color: remaining.abs() <= 0.01
                            ? AppColors.income
                            : AppColors.expense,
                      ),
                    ),
                  ),
                  if (_customSplitError != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      _customSplitError!,
                      style: const TextStyle(
                        color: AppColors.expense,
                        fontSize: 12,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                ],
                Card(
                  child: Column(
                    children: [
                      for (final m in bundle.members)
                        if (_splitType == 'equal')
                          CheckboxListTile(
                            title: Text(m.memberName),
                            value: _includedIds.contains(m.id),
                            onChanged: (checked) {
                              setState(() {
                                if (checked == true) {
                                  _includedIds.add(m.id);
                                } else if (_includedIds.length > 1) {
                                  _includedIds.remove(m.id);
                                }
                              });
                            },
                          )
                        else
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: TextFormField(
                              controller: _customCtrls[m.id],
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              inputFormatters: [
                                decimalInputFormatter(decimals: 2),
                              ],
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                labelText: '${m.memberName} Share (₹)',
                              ),
                              validator: (v) =>
                                  validateNonNegativeNumber(v, 'Share'),
                            ),
                          ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 28),
              SizedBox(
                height: 50,
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Save Expense'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
