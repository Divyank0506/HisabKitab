import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/form_helpers.dart';
import '../../accounts/data/accounts_repository.dart';
import '../../accounts/domain/account_model.dart';
import '../data/person_ledger_repository.dart';
import '../domain/person_ledger_model.dart';

class PersonLedgerFormScreen extends ConsumerStatefulWidget {
  const PersonLedgerFormScreen({
    super.key,
    required this.accounts,
    required this.initialDirection,
    this.editing,
  });

  final List<AccountModel> accounts;
  final String initialDirection;
  final PersonLedgerModel? editing;

  @override
  ConsumerState<PersonLedgerFormScreen> createState() =>
      _PersonLedgerFormScreenState();
}

class _PersonLedgerFormScreenState
    extends ConsumerState<PersonLedgerFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _amountCtrl;
  late final TextEditingController _noteCtrl;

  late String _direction;
  late int _accountId;
  late DateTime _occurredAt;
  DateTime? _dueDate;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    _nameCtrl = TextEditingController(text: e?.personName ?? '');
    _phoneCtrl = TextEditingController(text: e?.phone ?? '');
    _amountCtrl = TextEditingController(
      text: e != null
          ? (e.principalAmount == e.principalAmount.roundToDouble()
              ? e.principalAmount.toStringAsFixed(0)
              : e.principalAmount.toStringAsFixed(2))
          : '',
    );
    _noteCtrl = TextEditingController(text: e?.note ?? '');
    _direction = e?.direction ?? widget.initialDirection;
    final hasAcct = e != null && widget.accounts.any((a) => a.id == e.accountId);
    _accountId = hasAcct ? e.accountId : widget.accounts.first.id;
    _occurredAt = e?.occurredAt ?? DateTime.now();
    _dueDate = e?.dueDate;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final amount = double.parse(_amountCtrl.text.trim());
    final editing = widget.editing;

    if (editing != null && amount < editing.settledAmount) {
      showAppSnackBar(
        context,
        'Amount cannot be less than already settled (${CurrencyFormatter.format(editing.settledAmount)}).',
        isError: true,
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final repo = ref.read(personLedgerRepositoryProvider);
      if (editing == null) {
        await repo.createLedger(
          personName: _nameCtrl.text,
          phone: _phoneCtrl.text,
          direction: _direction,
          principalAmount: amount,
          accountId: _accountId,
          occurredAt: _occurredAt,
          dueDate: _dueDate,
          note: _noteCtrl.text,
        );
      } else {
        await repo.updateLedger(
          ledger: editing,
          personName: _nameCtrl.text,
          direction: _direction,
          principalAmount: amount,
          accountId: _accountId,
          phone: _phoneCtrl.text,
          occurredAt: _occurredAt,
          dueDate: _dueDate,
          note: _noteCtrl.text,
        );
      }
      ref.invalidate(accountsProvider);
      ref.invalidate(personLedgersProvider);
      if (mounted) {
        showAppSnackBar(
          context,
          editing == null ? 'Entry saved' : 'Entry updated',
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
        appBar: AppBar(
          title: Text(isEdit ? 'Edit Entry' : 'New Ledger Entry'),
        ),
        body: Form(
          key: _formKey,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'holding_for_them',
                    label: Text('To Pay'),
                    icon: Icon(Icons.south_west, size: 16),
                  ),
                  ButtonSegment(
                    value: 'lent_to_them',
                    label: Text('To Receive'),
                    icon: Icon(Icons.north_east, size: 16),
                  ),
                ],
                selected: {_direction},
                onSelectionChanged: (s) =>
                    setState(() => _direction = s.first),
              ),
              const SizedBox(height: 6),
              Text(
                _direction == 'holding_for_them'
                    ? 'Money you took or are keeping for someone (you need to return it)'
                    : 'Money you gave or lent to someone (they need to return it)',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 18),
              TextFormField(
                controller: _nameCtrl,
                autofocus: !isEdit,
                textInputAction: TextInputAction.next,
                decoration: requiredInputDecoration('Person Name'),
                validator: (v) => validateRequired(v, 'Person name'),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _phoneCtrl,
                textInputAction: TextInputAction.next,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Phone (optional)'),
                validator: validatePhoneOptional,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _amountCtrl,
                textInputAction: TextInputAction.next,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [decimalInputFormatter(decimals: 2)],
                decoration: requiredInputDecoration('Amount (₹)'),
                validator: (v) => validatePositiveNumber(v, 'Amount'),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(
                value: _accountId,
                decoration: requiredInputDecoration(
                  _direction == 'holding_for_them'
                      ? 'Received Into Account'
                      : 'Paid From Account',
                ),
                items: [
                  for (final a in widget.accounts)
                    DropdownMenuItem(value: a.id, child: Text(a.name)),
                ],
                onChanged: (v) => setState(() => _accountId = v!),
              ),
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.event_outlined),
                  title: const Text('Entry Date'),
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
              const SizedBox(height: 8),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.calendar_today_outlined),
                  title: const Text('Return Date (optional)'),
                  subtitle: Text(
                    _dueDate == null
                        ? 'Not set'
                        : DateFormat('dd MMM yyyy').format(_dueDate!),
                  ),
                  trailing: _dueDate == null
                      ? const Icon(Icons.chevron_right)
                      : IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () => setState(() => _dueDate = null),
                        ),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate:
                          _dueDate ?? DateTime.now().add(const Duration(days: 7)),
                      firstDate:
                          DateTime.now().subtract(const Duration(days: 365)),
                      lastDate: DateTime.now().add(const Duration(days: 3650)),
                    );
                    if (picked != null) {
                      setState(() => _dueDate = picked);
                    }
                  },
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _noteCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Note (optional)'),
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
                      : Text(isEdit ? 'Save Changes' : 'Save Entry'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
