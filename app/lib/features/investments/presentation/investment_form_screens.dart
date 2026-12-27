import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/form_helpers.dart';
import '../../accounts/data/accounts_repository.dart';
import '../../accounts/domain/account_model.dart';
import '../data/investments_repository.dart';
import '../domain/investment_model.dart';
import 'investments_screen.dart';

class InvestmentAssetFormScreen extends ConsumerStatefulWidget {
  const InvestmentAssetFormScreen({
    super.key,
    required this.existingAssets,
    this.editing,
    this.initialAssetType = 'stock',
  });

  final List<InvestmentSummary> existingAssets;
  final InvestmentModel? editing;
  final String initialAssetType;

  @override
  ConsumerState<InvestmentAssetFormScreen> createState() =>
      _InvestmentAssetFormScreenState();
}

class _InvestmentAssetFormScreenState
    extends ConsumerState<InvestmentAssetFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _symbolCtrl;
  late final TextEditingController _priceCtrl;
  late String _assetType;
  late String _selectedPreset;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final editing = widget.editing;
    final presets = ref.read(sharePresetsProvider);
    _assetType = editing?.assetType ?? widget.initialAssetType;
    _selectedPreset = presets.first.symbol;

    if (editing != null) {
      _nameCtrl = TextEditingController(text: editing.name);
      _symbolCtrl = TextEditingController(text: editing.symbol ?? '');
      _priceCtrl = TextEditingController(
        text: editing.currentPrice.toStringAsFixed(2),
      );
    } else if (_assetType == 'stock') {
      _nameCtrl = TextEditingController(text: presets.first.name);
      _symbolCtrl = TextEditingController(text: presets.first.symbol);
      _priceCtrl = TextEditingController(text: '0');
    } else {
      _nameCtrl = TextEditingController();
      _symbolCtrl = TextEditingController();
      _priceCtrl = TextEditingController(text: '0');
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _symbolCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final name = _nameCtrl.text.trim();
    final sym = _symbolCtrl.text.trim().toUpperCase();
    final price = double.tryParse(_priceCtrl.text.trim()) ?? 0;

    if (widget.editing == null &&
        _assetType == 'stock' &&
        sym.isNotEmpty &&
        widget.existingAssets.any((e) => e.investment.symbol == sym)) {
      showAppSnackBar(
        context,
        '$sym is already in your portfolio — use "Buy / Sell Lot" on its card.',
        isError: true,
      );
      return;
    }

    setState(() => _saving = true);
    try {
      if (widget.editing == null) {
        if (_assetType == 'stock' && sym.isNotEmpty) {
          await ref
              .read(sharePresetsProvider.notifier)
              .addCustom(SharePreset(symbol: sym, name: name));
        }
        await ref.read(investmentsRepositoryProvider).createInvestment(
              assetType: _assetType,
              symbol: sym,
              name: name,
              currentPrice: price,
            );
      } else {
        await ref.read(investmentsRepositoryProvider).updateInvestment(
              investment: widget.editing!,
              name: name,
              symbol: sym,
              currentPrice: price,
            );
      }
      ref.invalidate(investmentSummariesProvider);
      if (mounted) {
        showAppSnackBar(
          context,
          widget.editing == null ? 'Asset added' : 'Asset updated',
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
    final presets = ref.watch(sharePresetsProvider);
    final isEdit = widget.editing != null;

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        appBar: AppBar(
          title: Text(isEdit ? 'Edit Asset' : 'New Investment Asset'),
        ),
        body: Form(
          key: _formKey,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              if (!isEdit) ...[
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: 'stock',
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Share', maxLines: 1, softWrap: false),
                      ),
                    ),
                    ButtonSegment(
                      value: 'sip',
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('SIP', maxLines: 1, softWrap: false),
                      ),
                    ),
                    ButtonSegment(
                      value: 'gold',
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Gold', maxLines: 1, softWrap: false),
                      ),
                    ),
                  ],
                  selected: {_assetType},
                  onSelectionChanged: (s) {
                    setState(() {
                      _assetType = s.first;
                      if (_assetType == 'stock' &&
                          _selectedPreset != '__custom__') {
                        final match = presets
                            .where((p) => p.symbol == _selectedPreset)
                            .firstOrNull;
                        if (match != null) {
                          _symbolCtrl.text = match.symbol;
                          _nameCtrl.text = match.name;
                        }
                      } else if (_assetType != 'stock') {
                        _symbolCtrl.clear();
                        _nameCtrl.clear();
                      }
                    });
                  },
                ),
                const SizedBox(height: 18),
              ],
              if (!isEdit && _assetType == 'stock') ...[
                DropdownButtonFormField<String>(
                  value: _selectedPreset,
                  menuMaxHeight: 320,
                  decoration: requiredInputDecoration('Select Share'),
                  items: [
                    for (final p in presets)
                      DropdownMenuItem(
                        value: p.symbol,
                        child: Text('${p.symbol} • ${p.name}'),
                      ),
                    const DropdownMenuItem(
                      value: '__custom__',
                      child: Text('+ Add Custom Share...'),
                    ),
                  ],
                  onChanged: (v) {
                    setState(() {
                      _selectedPreset = v ?? '__custom__';
                      if (_selectedPreset == '__custom__') {
                        _symbolCtrl.clear();
                        _nameCtrl.clear();
                      } else {
                        final match = presets
                            .firstWhere((p) => p.symbol == _selectedPreset);
                        _symbolCtrl.text = match.symbol;
                        _nameCtrl.text = match.name;
                      }
                    });
                  },
                ),
                if (_selectedPreset == '__custom__') ...[
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _symbolCtrl,
                    textCapitalization: TextCapitalization.characters,
                    decoration: requiredInputDecoration(
                      'Share Symbol',
                      hintText: 'e.g. ZOMATO, WIPRO',
                    ),
                    validator: (v) => validateRequired(v, 'Share symbol'),
                  ),
                ],
                const SizedBox(height: 16),
              ] else if (isEdit && _assetType == 'stock') ...[
                TextFormField(
                  controller: _symbolCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: requiredInputDecoration('Symbol'),
                  validator: (v) => validateRequired(v, 'Symbol'),
                ),
                const SizedBox(height: 16),
              ],
              if (isEdit ||
                  _assetType != 'stock' ||
                  _selectedPreset == '__custom__') ...[
                TextFormField(
                  controller: _nameCtrl,
                  decoration: requiredInputDecoration(
                    _assetType == 'stock'
                        ? 'Company Name'
                        : (_assetType == 'sip'
                            ? 'Fund / SIP Name'
                            : 'Gold Label'),
                  ),
                  validator: (v) => validateRequired(v, 'Name'),
                ),
                const SizedBox(height: 16),
              ],
              TextFormField(
                controller: _priceCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [decimalInputFormatter(decimals: 4)],
                decoration: InputDecoration(
                  labelText: _assetType == 'gold'
                      ? 'Current Rate per Gram (₹)'
                      : 'Current Price / NAV (₹)',
                ),
                validator: (v) => validateNonNegativeNumber(v, 'Price'),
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
                      : Text(isEdit ? 'Save Changes' : 'Create Asset'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class InvestmentLotFormScreen extends ConsumerStatefulWidget {
  const InvestmentLotFormScreen({
    super.key,
    required this.summary,
    required this.accounts,
  });

  final InvestmentSummary summary;
  final List<AccountModel> accounts;

  @override
  ConsumerState<InvestmentLotFormScreen> createState() =>
      _InvestmentLotFormScreenState();
}

class _InvestmentLotFormScreenState
    extends ConsumerState<InvestmentLotFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _qtyCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _chargesCtrl = TextEditingController(text: '0');
  final _noteCtrl = TextEditingController();

  String _txType = 'buy';
  late int _accountId;
  DateTime _occurredAt = DateTime.now();
  bool _adjustBalance = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final isStock = widget.summary.investment.assetType == 'stock';
    final defaultAccount = isStock
        ? widget.accounts.firstWhere(
            (a) => a.type == 'broker',
            orElse: () => widget.accounts.first,
          )
        : widget.accounts.first;
    _accountId = defaultAccount.id;
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _priceCtrl.dispose();
    _chargesCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  double get _previewTotal {
    final qty = double.tryParse(_qtyCtrl.text) ?? 0;
    final price = double.tryParse(_priceCtrl.text) ?? 0;
    final charges = double.tryParse(_chargesCtrl.text) ?? 0;
    if (_txType == 'dividend') return price;
    final base = qty * price;
    return _txType == 'buy' ? base + charges : (base - charges).clamp(0, base);
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_txType == 'sell' && _previewTotal <= 0) {
      showAppSnackBar(
        context,
        'Charges cannot exceed the total sale value.',
        isError: true,
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final qty = _txType == 'dividend' ? 1.0 : double.parse(_qtyCtrl.text.trim());
      final price = double.parse(_priceCtrl.text.trim());
      final charges = double.tryParse(_chargesCtrl.text.trim()) ?? 0;

      await ref.read(investmentsRepositoryProvider).addLotTransaction(
            investmentId: widget.summary.investment.id,
            accountId: _accountId,
            txType: _txType,
            quantity: qty,
            pricePerUnit: price,
            charges: _txType == 'dividend' ? 0 : charges,
            occurredAt: _occurredAt,
            note: _noteCtrl.text,
            adjustBalance: _adjustBalance,
          );
      ref.invalidate(accountsProvider);
      ref.invalidate(investmentSummariesProvider);
      if (mounted) {
        showAppSnackBar(context, 'Lot recorded');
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
    final inv = widget.summary.investment;

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        appBar: AppBar(title: Text('Log ${inv.symbol ?? inv.name}')),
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
                    value: 'buy',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Buy', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'sell',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Sell', maxLines: 1, softWrap: false),
                    ),
                  ),
                  ButtonSegment(
                    value: 'dividend',
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Dividend', maxLines: 1, softWrap: false),
                    ),
                  ),
                ],
                selected: {_txType},
                onSelectionChanged: (s) => setState(() => _txType = s.first),
              ),
              const SizedBox(height: 18),
              if (_txType != 'dividend') ...[
                TextFormField(
                  controller: _qtyCtrl,
                  autofocus: true,
                  textInputAction: TextInputAction.next,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [decimalInputFormatter(decimals: 4)],
                  onChanged: (_) => setState(() {}),
                  decoration: requiredInputDecoration(
                    inv.assetType == 'gold'
                        ? 'Grams'
                        : (inv.assetType == 'sip'
                            ? 'Units'
                            : 'Quantity (Shares)'),
                  ),
                  validator: (v) {
                    if (_txType == 'sell') {
                      return validateMaxAmount(
                        v,
                        widget.summary.heldQuantity,
                        'Sell quantity',
                      );
                    }
                    return validatePositiveNumber(v, 'Quantity');
                  },
                ),
                const SizedBox(height: 16),
              ],
              TextFormField(
                controller: _priceCtrl,
                textInputAction: TextInputAction.next,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [decimalInputFormatter(decimals: 4)],
                onChanged: (_) => setState(() {}),
                decoration: requiredInputDecoration(
                  _txType == 'dividend'
                      ? 'Dividend Amount (₹)'
                      : (inv.assetType == 'gold'
                          ? 'Price per Gram (₹)'
                          : (inv.assetType == 'sip'
                              ? 'NAV per Unit (₹)'
                              : 'Buy/Sell Price per Share (₹)')),
                ),
                validator: (v) => validatePositiveNumber(
                  v,
                  _txType == 'dividend' ? 'Dividend' : 'Price',
                ),
              ),
              if (_txType != 'dividend') ...[
                const SizedBox(height: 16),
                TextFormField(
                  controller: _chargesCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [decimalInputFormatter(decimals: 2)],
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Brokerage / Charges (₹)',
                  ),
                  validator: (v) => validateNonNegativeNumber(v, 'Charges'),
                ),
              ],
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.investment.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Net Total: ${CurrencyFormatter.format(_previewTotal)}',
                  style: AppTheme.tabularNumber.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: AppColors.investment,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(
                value: _accountId,
                decoration: requiredInputDecoration('Account'),
                items: [
                  for (final a in widget.accounts)
                    DropdownMenuItem(value: a.id, child: Text(a.name)),
                ],
                onChanged: (v) => setState(() => _accountId = v!),
              ),
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.calendar_today_outlined),
                  title: const Text('Date'),
                  subtitle: Text(DateFormat('dd MMM yyyy').format(_occurredAt)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _occurredAt,
                      firstDate: DateTime(2000),
                      lastDate: DateTime.now(),
                    );
                    if (picked != null) {
                      setState(() => _occurredAt = picked);
                    }
                  },
                ),
              ),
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
                      : const Text('Save Lot'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
