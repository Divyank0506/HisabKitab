import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/demo/demo_store.dart';
import '../../auth/data/auth_repository.dart';
import '../domain/investment_model.dart';

final investmentsRepositoryProvider = Provider<InvestmentsRepository>((ref) {
  return InvestmentsRepository(ref);
});

final investmentSummariesProvider =
    FutureProvider<List<InvestmentSummary>>((ref) async {
  return ref.read(investmentsRepositoryProvider).fetchPortfolio();
});

class InvestmentsRepository {
  InvestmentsRepository(this._ref);

  final Ref _ref;

  SupabaseClient? get _client =>
      SupabaseConfig.isConfigured ? Supabase.instance.client : null;

  String? get _token => _ref.read(authSessionProvider)?.token;

  Future<List<InvestmentSummary>> fetchPortfolio() async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      final txByInv = <int, List<InvestmentTransactionModel>>{};
      for (final tx in store.investmentTransactions) {
        txByInv.putIfAbsent(tx.investmentId, () => []).add(tx);
      }
      return [
        for (final inv in store.investments)
          InvestmentSummary.compute(
            investment: inv,
            transactions: txByInv[inv.id] ?? const [],
          ),
      ];
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) return const [];

    final invRows = await client.rpc<List<dynamic>>(
      'PR_INV_Investment_SelectByUser',
      params: {'p_token': token},
    );
    final txRows = await client.rpc<List<dynamic>>(
      'PR_INV_InvestmentTransaction_SelectByUser',
      params: {'p_token': token},
    );

    final investments = invRows
        .map((e) => InvestmentModel.fromJson(e as Map<String, dynamic>))
        .toList();

    final txByInvestment = <int, List<InvestmentTransactionModel>>{};
    for (final raw in txRows) {
      final tx = InvestmentTransactionModel.fromJson(raw as Map<String, dynamic>);
      txByInvestment.putIfAbsent(tx.investmentId, () => []).add(tx);
    }

    return [
      for (final inv in investments)
        InvestmentSummary.compute(
          investment: inv,
          transactions: txByInvestment[inv.id] ?? const [],
        ),
    ];
  }

  Future<int> createInvestment({
    required String assetType,
    String? symbol,
    required String name,
    String? exchange,
    double currentPrice = 0,
    int? sipDayOfMonth,
  }) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      final id = store.nextId();
      store.investments.insert(
        0,
        InvestmentModel(
          id: id,
          userId: 1,
          assetType: assetType,
          symbol: symbol?.trim().isEmpty == true ? null : symbol?.trim().toUpperCase(),
          name: name.trim(),
          exchange: exchange?.trim(),
          currentPrice: currentPrice,
          sipDayOfMonth: sipDayOfMonth,
        ),
      );
      return id;
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) {
      throw StateError('Sign in required.');
    }

    return client.rpc<int>(
      'PR_INV_Investment_Insert',
      params: {
        'p_token': token,
        'p_assettype': assetType,
        'p_assetname': name.trim(),
        'p_symbol': symbol?.trim(),
        'p_exchange': exchange?.trim(),
        'p_currentprice': currentPrice,
        'p_sipdayofmonth': sipDayOfMonth,
      },
    );
  }

  Future<int> addLotTransaction({
    required int investmentId,
    required int accountId,
    required String txType,
    required double quantity,
    required double pricePerUnit,
    double charges = 0,
    required DateTime occurredAt,
    String? note,
    bool adjustBalance = true,
  }) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      final id = store.nextId();
      final base = quantity * pricePerUnit;
      final total = txType == 'buy' ? base + charges : base - charges;
      store.investmentTransactions.add(
        InvestmentTransactionModel(
          id: id,
          investmentId: investmentId,
          accountId: accountId,
          txType: txType,
          quantity: quantity,
          pricePerUnit: pricePerUnit,
          charges: charges,
          totalAmount: total,
          occurredAt: occurredAt,
          note: note?.trim(),
        ),
      );
      if (adjustBalance) {
        store.adjustAccountBalance(accountId, txType == 'buy' ? -total : total);
      }
      return id;
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) {
      throw StateError('Sign in required.');
    }

    return client.rpc<int>(
      'PR_INV_InvestmentTransaction_Insert',
      params: {
        'p_token': token,
        'p_investmentid': investmentId,
        'p_accountid': accountId,
        'p_txtype': txType,
        'p_quantity': quantity,
        'p_priceperunit': pricePerUnit,
        'p_charges': charges,
        'p_occurredat': occurredAt.toUtc().toIso8601String(),
        'p_note': note?.trim(),
        'p_adjustbalance': adjustBalance,
      },
    );
  }

  Future<void> updateCurrentPrice({
    required int investmentId,
    required double currentPrice,
  }) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      final idx = store.investments.indexWhere((i) => i.id == investmentId);
      if (idx >= 0) {
        final inv = store.investments[idx];
        store.investments[idx] = InvestmentModel(
          id: inv.id,
          userId: inv.userId,
          assetType: inv.assetType,
          symbol: inv.symbol,
          name: inv.name,
          exchange: inv.exchange,
          currentPrice: currentPrice,
          sipDayOfMonth: inv.sipDayOfMonth,
          note: inv.note,
        );
      }
      return;
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) {
      throw StateError('Sign in required.');
    }

    await client.rpc<bool>(
      'PR_INV_Investment_UpdatePrice',
      params: {
        'p_token': token,
        'p_investmentid': investmentId,
        'p_currentprice': currentPrice,
      },
    );
  }

  Future<void> deleteLotTransaction(InvestmentTransactionModel lot) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      store.investmentTransactions.removeWhere((t) => t.id == lot.id);
      store.adjustAccountBalance(
        lot.accountId,
        lot.txType == 'buy' ? lot.totalAmount : -lot.totalAmount,
      );
      return;
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) {
      throw StateError('Sign in required.');
    }
    await client.rpc<bool>(
      'PR_INV_InvestmentTransaction_Delete',
      params: {'p_token': token, 'p_investmenttransactionid': lot.id},
    );
  }

  Future<void> updateInvestment({
    required InvestmentModel investment,
    required String name,
    String? symbol,
    required double currentPrice,
  }) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      final idx =
          store.investments.indexWhere((i) => i.id == investment.id);
      if (idx >= 0) {
        store.investments[idx] = InvestmentModel(
          id: investment.id,
          userId: investment.userId,
          assetType: investment.assetType,
          symbol: symbol?.trim().isEmpty == true
              ? null
              : symbol?.trim().toUpperCase(),
          name: name.trim(),
          exchange: investment.exchange,
          currentPrice: currentPrice,
          sipDayOfMonth: investment.sipDayOfMonth,
          note: investment.note,
        );
      }
      return;
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) {
      throw StateError('Sign in required.');
    }
    await client.rpc<bool>(
      'PR_INV_Investment_Update',
      params: {
        'p_token': token,
        'p_investmentid': investment.id,
        'p_assetname': name.trim(),
        'p_symbol': symbol?.trim(),
        'p_currentprice': currentPrice,
      },
    );
  }
}
