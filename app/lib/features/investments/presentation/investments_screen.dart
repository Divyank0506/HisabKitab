import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/form_helpers.dart';
import '../../../core/widgets/app_filter_chips.dart';
import '../../accounts/data/accounts_repository.dart';
import '../../accounts/domain/account_model.dart';
import '../data/investments_repository.dart';
import '../data/live_price_service.dart';
import '../domain/investment_model.dart';
import 'investment_form_screens.dart';

class SharePreset {
  const SharePreset({required this.symbol, required this.name});

  final String symbol;
  final String name;

  Map<String, dynamic> toJson() => {'symbol': symbol, 'name': name};

  factory SharePreset.fromJson(Map<String, dynamic> json) => SharePreset(
        symbol: json['symbol'] as String,
        name: json['name'] as String,
      );
}

const _defaultSharePresets = <SharePreset>[
  SharePreset(symbol: 'RELIANCE', name: 'Reliance Industries'),
  SharePreset(symbol: 'TCS', name: 'Tata Consultancy Services'),
  SharePreset(symbol: 'INFY', name: 'Infosys'),
  SharePreset(symbol: 'HDFCBANK', name: 'HDFC Bank'),
  SharePreset(symbol: 'ICICIBANK', name: 'ICICI Bank'),
  SharePreset(symbol: 'SBIN', name: 'State Bank of India'),
  SharePreset(symbol: 'TATAMOTORS', name: 'Tata Motors'),
  SharePreset(symbol: 'ITC', name: 'ITC Limited'),
  SharePreset(symbol: 'BHARTIARTL', name: 'Bharti Airtel'),
  SharePreset(symbol: 'LT', name: 'Larsen & Toubro'),
];

const _kCustomSharesKey = 'custom_share_presets';

final sharePresetsProvider =
    StateNotifierProvider<SharePresetsNotifier, List<SharePreset>>(
  (ref) => SharePresetsNotifier(),
);

class SharePresetsNotifier extends StateNotifier<List<SharePreset>> {
  SharePresetsNotifier() : super(_defaultSharePresets) {
    _loadCustom();
  }

  Future<void> _loadCustom() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kCustomSharesKey);
    if (raw == null) return;
    final decoded = (jsonDecode(raw) as List<dynamic>)
        .map((e) => SharePreset.fromJson(e as Map<String, dynamic>))
        .toList();
    final merged = [..._defaultSharePresets];
    for (final item in decoded) {
      if (!merged.any((p) => p.symbol == item.symbol)) {
        merged.add(item);
      }
    }
    state = merged;
  }

  Future<void> addCustom(SharePreset preset) async {
    if (state.any((p) => p.symbol == preset.symbol)) return;
    state = [...state, preset];
    final customOnly = state
        .where((p) => !_defaultSharePresets.any((d) => d.symbol == p.symbol))
        .map((p) => p.toJson())
        .toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kCustomSharesKey, jsonEncode(customOnly));
  }
}

class InvestmentsScreen extends ConsumerStatefulWidget {
  const InvestmentsScreen({super.key});

  @override
  ConsumerState<InvestmentsScreen> createState() => _InvestmentsScreenState();
}

class _InvestmentsScreenState extends ConsumerState<InvestmentsScreen> {
  String _typeFilter = 'all';
  bool _fetchingLivePrices = false;

  Future<void> _refresh() async {
    ref.invalidate(accountsProvider);
    ref.invalidate(investmentSummariesProvider);
  }

  Future<void> _fetchLivePrices(List<InvestmentSummary> holdings) async {
    if (_fetchingLivePrices) return;
    if (holdings.isEmpty) {
      showAppSnackBar(context, 'No investments to refresh.');
      return;
    }

    setState(() => _fetchingLivePrices = true);
    try {
      final result = await LivePriceService.refreshAll(
        holdings: holdings,
        repository: ref.read(investmentsRepositoryProvider),
      );
      ref.invalidate(investmentSummariesProvider);
      if (mounted) {
        showAppSnackBar(
          context,
          result.toSummaryMessage(),
          isError: result.updated == 0 && result.failed.isNotEmpty,
        );
      }
    } catch (e) {
      if (mounted) {
        showAppSnackBar(context, friendlyErrorMessage(e), isError: true);
      }
    } finally {
      if (mounted) setState(() => _fetchingLivePrices = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider).valueOrNull ?? const [];
    final portfolioAsync = ref.watch(investmentSummariesProvider);
    final currentHoldings = portfolioAsync.valueOrNull ?? const [];

    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        title: const Text('Investments'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton.icon(
              onPressed: _fetchingLivePrices
                  ? null
                  : () => _fetchLivePrices(currentHoldings),
              icon: _fetchingLivePrices
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.sync, size: 18),
              label: Text(_fetchingLivePrices ? 'Fetching...' : 'Live Price'),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => InvestmentAssetFormScreen(
              existingAssets: portfolioAsync.valueOrNull ?? const [],
              initialAssetType: _typeFilter == 'all' ? 'stock' : _typeFilter,
            ),
          ),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Add Asset'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 12, 0, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: AppFilterChips<String>(
                selected: _typeFilter,
                onSelected: (v) => setState(() => _typeFilter = v),
                options: const [
                  AppFilterChipOption(
                    value: 'all',
                    label: 'All',
                    icon: Icons.layers_outlined,
                  ),
                  AppFilterChipOption(
                    value: 'stock',
                    label: 'Shares',
                    icon: Icons.trending_up,
                  ),
                  AppFilterChipOption(
                    value: 'sip',
                    label: 'SIP',
                    icon: Icons.autorenew,
                  ),
                  AppFilterChipOption(
                    value: 'gold',
                    label: 'Gold',
                    icon: Icons.workspace_premium_outlined,
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: portfolioAsync.when(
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
                final filtered = _typeFilter == 'all'
                    ? items
                    : items
                        .where((s) => s.investment.assetType == _typeFilter)
                        .toList();

                if (filtered.isEmpty) {
                  return RefreshIndicator(
                    onRefresh: _refresh,
                    child: ListView(
                      children: const [
                        SizedBox(height: 80),
                        Center(
                          child: Column(
                            children: [
                              Icon(Icons.trending_up_outlined, size: 48),
                              SizedBox(height: 8),
                              Text(
                                'No investments yet.\nTap "Add Asset" to add a Share, SIP, or Gold.',
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }

                final totalInvested = filtered.fold<double>(
                    0, (sum, s) => sum + s.investedCostBasis);
                final totalCurrent =
                    filtered.fold<double>(0, (sum, s) => sum + s.currentValue);
                final totalPnl = totalCurrent - totalInvested;
                final pnlPct = totalInvested > 0
                    ? (totalPnl / totalInvested) * 100
                    : 0.0;
                final pnlColor =
                    totalPnl >= 0 ? AppColors.income : AppColors.expense;

                return RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
                    itemCount: filtered.length + 1,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return _PortfolioHeaderCard(
                          items: filtered,
                          totalCurrent: totalCurrent,
                          totalInvested: totalInvested,
                          totalPnl: totalPnl,
                          pnlPct: pnlPct,
                          pnlColor: pnlColor,
                        );
                      }
                      final summary = filtered[index - 1];
                      return _InvestmentCard(
                        summary: summary,
                        onAddLot: accounts.isEmpty
                            ? null
                            : () => Navigator.of(context, rootNavigator: true).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => InvestmentLotFormScreen(
                                      summary: summary,
                                      accounts: accounts,
                                    ),
                                  ),
                                ),
                        onUpdatePrice: () => _showUpdatePriceDialog(
                          context,
                          summary.investment,
                        ),
                        onEditAsset: () => Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                            builder: (_) => InvestmentAssetFormScreen(
                              existingAssets: items,
                              editing: summary.investment,
                            ),
                          ),
                        ),
                        onDeleteLot: (lot) => _confirmDeleteLot(lot),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteLot(InvestmentTransactionModel lot) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Lot?'),
        content: Text(
          'Delete ${lot.txType.toUpperCase()} (${CurrencyFormatter.format(lot.totalAmount)}) and reverse account balance?',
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
      await ref.read(investmentsRepositoryProvider).deleteLotTransaction(lot);
      ref.invalidate(accountsProvider);
      ref.invalidate(investmentSummariesProvider);
      if (mounted) showAppSnackBar(context, 'Lot deleted');
    } catch (e) {
      if (mounted) showAppSnackBar(context, friendlyErrorMessage(e), isError: true);
    }
  }

  Future<void> _showAddAssetDialog(
    BuildContext context,
    List<InvestmentSummary> existing,
  ) async {
    final formKey = GlobalKey<FormState>();
    final presets = ref.read(sharePresetsProvider);
    final nameCtrl = TextEditingController();
    final symbolCtrl = TextEditingController();
    final priceCtrl = TextEditingController(text: '0');
    String assetType = _typeFilter == 'all' ? 'stock' : _typeFilter;
    String selectedPreset = presets.first.symbol;
    bool saving = false;

    if (assetType == 'stock') {
      symbolCtrl.text = presets.first.symbol;
      nameCtrl.text = presets.first.name;
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('New Investment Asset'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'stock', label: Text('Share')),
                      ButtonSegment(value: 'sip', label: Text('SIP')),
                      ButtonSegment(value: 'gold', label: Text('Gold')),
                    ],
                    selected: {assetType},
                    onSelectionChanged: (s) {
                      setDialogState(() {
                        assetType = s.first;
                        if (assetType == 'stock' &&
                            selectedPreset != '__custom__') {
                          final match = presets
                              .where((p) => p.symbol == selectedPreset)
                              .firstOrNull;
                          if (match != null) {
                            symbolCtrl.text = match.symbol;
                            nameCtrl.text = match.name;
                          }
                        } else if (assetType != 'stock') {
                          symbolCtrl.clear();
                          nameCtrl.clear();
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  if (assetType == 'stock') ...[
                    DropdownButtonFormField<String>(
                      value: selectedPreset,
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
                        setDialogState(() {
                          selectedPreset = v ?? '__custom__';
                          if (selectedPreset == '__custom__') {
                            symbolCtrl.clear();
                            nameCtrl.clear();
                          } else {
                            final match = presets
                                .firstWhere((p) => p.symbol == selectedPreset);
                            symbolCtrl.text = match.symbol;
                            nameCtrl.text = match.name;
                          }
                        });
                      },
                    ),
                    if (selectedPreset == '__custom__') ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: symbolCtrl,
                        textCapitalization: TextCapitalization.characters,
                        decoration: requiredInputDecoration(
                          'Share Symbol',
                          hintText: 'e.g. ZOMATO, WIPRO',
                        ),
                        validator: (v) => validateRequired(v, 'Share symbol'),
                      ),
                    ],
                    const SizedBox(height: 12),
                  ],
                  if (assetType != 'stock' || selectedPreset == '__custom__')
                    TextFormField(
                      controller: nameCtrl,
                      decoration: requiredInputDecoration(
                        assetType == 'stock'
                            ? 'Company Name'
                            : (assetType == 'sip'
                                ? 'Fund / SIP Name'
                                : 'Gold Label'),
                      ),
                      validator: (v) => validateRequired(v, 'Name'),
                    ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: priceCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [decimalInputFormatter(decimals: 4)],
                    decoration: InputDecoration(
                      labelText: assetType == 'gold'
                          ? 'Current Rate per Gram (₹)'
                          : 'Current Price / NAV (₹)',
                    ),
                    validator: (v) => validateNonNegativeNumber(v, 'Price'),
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
                      final name = nameCtrl.text.trim();
                      final sym = symbolCtrl.text.trim().toUpperCase();

                      // Prevent creating duplicate stock card
                      if (assetType == 'stock' &&
                          sym.isNotEmpty &&
                          existing.any((e) => e.investment.symbol == sym)) {
                        showAppSnackBar(
                          context,
                          '$sym is already in your portfolio—use "Buy / Sell Lot" on its card.',
                          isError: true,
                        );
                        return;
                      }

                      setDialogState(() => saving = true);
                      try {
                        if (assetType == 'stock' && sym.isNotEmpty) {
                          await ref
                              .read(sharePresetsProvider.notifier)
                              .addCustom(SharePreset(symbol: sym, name: name));
                        }
                        await ref
                            .read(investmentsRepositoryProvider)
                            .createInvestment(
                              assetType: assetType,
                              symbol: sym,
                              name: name,
                              currentPrice:
                                  double.tryParse(priceCtrl.text) ?? 0,
                            );
                        ref.invalidate(investmentSummariesProvider);
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          showAppSnackBar(context, 'Asset added');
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
                  : const Text('Create'),
            ),
          ],
        ),
      ),
    );

    Future<void>.delayed(const Duration(milliseconds: 300), () {
      nameCtrl.dispose();
      symbolCtrl.dispose();
      priceCtrl.dispose();
    });
  }

  Future<void> _showAddLotDialog(
    BuildContext context,
    InvestmentSummary summary,
    List<AccountModel> accounts,
  ) async {
    final investment = summary.investment;
    final formKey = GlobalKey<FormState>();
    final qtyCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final chargesCtrl = TextEditingController(text: '0');
    final noteCtrl = TextEditingController();
    String txType = 'buy';
    int accountId = accounts.first.id;
    DateTime occurredAt = DateTime.now();
    bool saving = false;

    double computePreviewTotal() {
      final qty = double.tryParse(qtyCtrl.text) ?? 0;
      final price = double.tryParse(priceCtrl.text) ?? 0;
      final charges = double.tryParse(chargesCtrl.text) ?? 0;
      if (txType == 'dividend') return price;
      final base = qty * price;
      return txType == 'buy' ? base + charges : (base - charges).clamp(0, base);
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Log ${investment.symbol ?? investment.name}'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'buy', label: Text('Buy')),
                      ButtonSegment(value: 'sell', label: Text('Sell')),
                      ButtonSegment(value: 'dividend', label: Text('Dividend')),
                    ],
                    selected: {txType},
                    onSelectionChanged: (s) =>
                        setDialogState(() => txType = s.first),
                  ),
                  const SizedBox(height: 12),
                  if (txType != 'dividend') ...[
                    TextFormField(
                      controller: qtyCtrl,
                      autofocus: true,
                      textInputAction: TextInputAction.next,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [decimalInputFormatter(decimals: 4)],
                      onChanged: (_) => setDialogState(() {}),
                      decoration: requiredInputDecoration(
                        investment.assetType == 'gold'
                            ? 'Grams'
                            : (investment.assetType == 'sip'
                                ? 'Units'
                                : 'Quantity (Shares)'),
                      ),
                      validator: (v) {
                        if (txType == 'sell') {
                          return validateMaxAmount(
                            v,
                            summary.heldQuantity,
                            'Sell quantity',
                          );
                        }
                        return validatePositiveNumber(v, 'Quantity');
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextFormField(
                    controller: priceCtrl,
                    textInputAction: TextInputAction.next,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [decimalInputFormatter(decimals: 4)],
                    onChanged: (_) => setDialogState(() {}),
                    decoration: requiredInputDecoration(
                      txType == 'dividend'
                          ? 'Dividend Amount (₹)'
                          : (investment.assetType == 'gold'
                              ? 'Price per Gram (₹)'
                              : (investment.assetType == 'sip'
                                  ? 'NAV per Unit (₹)'
                                  : 'Buy/Sell Price per Share (₹)')),
                    ),
                    validator: (v) => validatePositiveNumber(
                      v,
                      txType == 'dividend' ? 'Dividend' : 'Price',
                    ),
                  ),
                  if (txType != 'dividend') ...[
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: chargesCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [decimalInputFormatter(decimals: 2)],
                      onChanged: (_) => setDialogState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Brokerage / Charges (₹)',
                      ),
                      validator: (v) =>
                          validateNonNegativeNumber(v, 'Charges'),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.investment.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Net Total: ${CurrencyFormatter.format(computePreviewTotal())}',
                      style: AppTheme.tabularNumber.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.investment,
                      ),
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
                  const SizedBox(height: 8),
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
                        firstDate: DateTime(2000),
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
              onPressed: saving
                  ? null
                  : () async {
                      if (!(formKey.currentState?.validate() ?? false)) return;
                      setDialogState(() => saving = true);
                      try {
                        final qty = txType == 'dividend'
                            ? 1.0
                            : double.parse(qtyCtrl.text.trim());
                        final price = double.parse(priceCtrl.text.trim());
                        final charges =
                            double.tryParse(chargesCtrl.text.trim()) ?? 0;

                        await ref
                            .read(investmentsRepositoryProvider)
                            .addLotTransaction(
                              investmentId: investment.id,
                              accountId: accountId,
                              txType: txType,
                              quantity: qty,
                              pricePerUnit: price,
                              charges: txType == 'dividend' ? 0 : charges,
                              occurredAt: occurredAt,
                              note: noteCtrl.text,
                            );
                        ref.invalidate(accountsProvider);
                        ref.invalidate(investmentSummariesProvider);
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          showAppSnackBar(context, 'Lot recorded');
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
                  : const Text('Save Lot'),
            ),
          ],
        ),
      ),
    );

    Future<void>.delayed(const Duration(milliseconds: 300), () {
      qtyCtrl.dispose();
      priceCtrl.dispose();
      chargesCtrl.dispose();
      noteCtrl.dispose();
    });
  }

  Future<void> _showUpdatePriceDialog(
    BuildContext context,
    InvestmentModel investment,
  ) async {
    final formKey = GlobalKey<FormState>();
    final ctrl = TextEditingController(
      text: investment.currentPrice.toStringAsFixed(2),
    );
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
                  'Update ${investment.symbol ?? investment.name} Price',
                  style: Theme.of(ctx)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: ctrl,
                  autofocus: true,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [decimalInputFormatter(decimals: 4)],
                  decoration: requiredInputDecoration('Current Price (₹)'),
                  validator: (v) => validateNonNegativeNumber(v, 'Price'),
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
                            final price =
                                double.tryParse(ctrl.text.trim()) ?? 0;
                            await ref
                                .read(investmentsRepositoryProvider)
                                .updateCurrentPrice(
                                  investmentId: investment.id,
                                  currentPrice: price,
                                );
                            ref.invalidate(investmentSummariesProvider);
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) {
                              showAppSnackBar(context, 'Price updated');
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
                      : const Text('Update Price'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    Future<void>.delayed(const Duration(milliseconds: 300), () {
      ctrl.dispose();
    });
  }

  Future<void> _showEditAssetDialog(
    BuildContext context,
    InvestmentModel investment,
  ) async {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: investment.name);
    final symCtrl = TextEditingController(text: investment.symbol ?? '');
    final priceCtrl = TextEditingController(
      text: investment.currentPrice.toStringAsFixed(2),
    );
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Edit Asset'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (investment.assetType == 'stock') ...[
                    TextFormField(
                      controller: symCtrl,
                      textCapitalization: TextCapitalization.characters,
                      decoration: requiredInputDecoration('Symbol'),
                      validator: (v) => validateRequired(v, 'Symbol'),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextFormField(
                    controller: nameCtrl,
                    decoration: requiredInputDecoration('Asset Name'),
                    validator: (v) => validateRequired(v, 'Asset name'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: priceCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [decimalInputFormatter(decimals: 4)],
                    decoration: requiredInputDecoration('Current Price (₹)'),
                    validator: (v) => validateNonNegativeNumber(v, 'Price'),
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
                            .read(investmentsRepositoryProvider)
                            .updateInvestment(
                              investment: investment,
                              name: nameCtrl.text,
                              symbol: symCtrl.text,
                              currentPrice:
                                  double.tryParse(priceCtrl.text.trim()) ?? 0,
                            );
                        ref.invalidate(investmentSummariesProvider);
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) showAppSnackBar(context, 'Asset updated');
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
      symCtrl.dispose();
      priceCtrl.dispose();
    });
  }
}

class _PortfolioHeaderCard extends StatelessWidget {
  const _PortfolioHeaderCard({
    required this.items,
    required this.totalCurrent,
    required this.totalInvested,
    required this.totalPnl,
    required this.pnlPct,
    required this.pnlColor,
  });

  final List<InvestmentSummary> items;
  final double totalCurrent;
  final double totalInvested;
  final double totalPnl;
  final double pnlPct;
  final Color pnlColor;

  @override
  Widget build(BuildContext context) {
    final stockVal = items
        .where((s) => s.investment.assetType == 'stock')
        .fold<double>(0, (sum, s) => sum + s.currentValue);
    final sipVal = items
        .where((s) => s.investment.assetType == 'sip')
        .fold<double>(0, (sum, s) => sum + s.currentValue);
    final goldVal = items
        .where((s) => s.investment.assetType == 'gold')
        .fold<double>(0, (sum, s) => sum + s.currentValue);

    return Card(
      color: Theme.of(context)
          .colorScheme
          .surfaceContainerHighest
          .withValues(alpha: 0.35),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Current Value',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                    Text(
                      CurrencyFormatter.format(totalCurrent),
                      style: AppTheme.tabularNumber.copyWith(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Invested: ${CurrencyFormatter.format(totalInvested)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: pnlColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${totalPnl >= 0 ? '+' : ''}${CurrencyFormatter.format(totalPnl)} (${pnlPct.toStringAsFixed(1)}%)',
                    style: AppTheme.tabularNumber.copyWith(
                      color: pnlColor,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
            if (totalCurrent > 0) ...[
              const SizedBox(height: 10),
              Text(
                'Shares ${((stockVal / totalCurrent) * 100).toStringAsFixed(0)}%'
                ' • SIP ${((sipVal / totalCurrent) * 100).toStringAsFixed(0)}%'
                ' • Gold ${((goldVal / totalCurrent) * 100).toStringAsFixed(0)}%',
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InvestmentCard extends StatelessWidget {
  const _InvestmentCard({
    required this.summary,
    this.onAddLot,
    required this.onUpdatePrice,
    required this.onEditAsset,
    required this.onDeleteLot,
  });

  final InvestmentSummary summary;
  final VoidCallback? onAddLot;
  final VoidCallback onUpdatePrice;
  final VoidCallback onEditAsset;
  final void Function(InvestmentTransactionModel lot) onDeleteLot;

  @override
  Widget build(BuildContext context) {
    final inv = summary.investment;
    final pnlColor =
        summary.unrealizedPnl >= 0 ? AppColors.income : AppColors.expense;

    return Card(
      child: ExpansionTile(
        title: Text(
          inv.symbol != null && inv.symbol!.isNotEmpty
              ? '${inv.symbol} • ${inv.name}'
              : inv.name,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          'Qty: ${formatQuantity(summary.heldQuantity)}'
          ' • Avg Price: ${CurrencyFormatter.format(summary.averageBuyPrice)}'
          ' • Current: ${CurrencyFormatter.format(inv.currentPrice)}',
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              CurrencyFormatter.format(summary.currentValue),
              style: AppTheme.tabularNumber.copyWith(fontWeight: FontWeight.bold),
            ),
            Text(
              '${summary.unrealizedPnl >= 0 ? '+' : ''}${CurrencyFormatter.format(summary.unrealizedPnl)}',
              style: AppTheme.tabularNumber.copyWith(
                color: pnlColor,
                fontSize: 12,
              ),
            ),
          ],
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        children: [
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: onAddLot,
                icon: const Icon(Icons.add_chart, size: 18),
                label: const Text('Buy / Sell Lot'),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: onUpdatePrice,
                icon: const Icon(Icons.price_change_outlined, size: 18),
                label: const Text('Update Price'),
              ),
              TextButton.icon(
                onPressed: onEditAsset,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Edit'),
              ),
            ],
          ),
          const Divider(),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Price History (${summary.lots.length} lots)',
              style: Theme.of(context).textTheme.labelLarge,
            ),
          ),
          const SizedBox(height: 6),
          if (summary.lots.isEmpty)
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('No buy/sell lots recorded yet.'),
            )
          else
            for (final lot in summary.lots)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  lot.txType == 'dividend'
                      ? 'DIVIDEND'
                      : '${lot.txType.toUpperCase()} ${formatQuantity(lot.quantity)} @ ${CurrencyFormatter.format(lot.pricePerUnit)}',
                ),
                subtitle: Text(
                  DateFormat('dd MMM yyyy').format(lot.occurredAt),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      CurrencyFormatter.format(lot.totalAmount),
                      style: AppTheme.tabularNumber.copyWith(
                        color: lot.txType == 'buy'
                            ? AppColors.investment
                            : AppColors.income,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Delete Lot',
                      icon: const Icon(Icons.delete_outline, size: 18),
                      onPressed: () => onDeleteLot(lot),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
