import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/demo/demo_store.dart';
import '../../auth/data/auth_repository.dart';
import '../domain/category_model.dart';
import '../domain/transaction_model.dart';

final transactionsRepositoryProvider = Provider<TransactionsRepository>((ref) {
  return TransactionsRepository(ref);
});

final categoriesProvider = FutureProvider<List<CategoryModel>>((ref) async {
  return ref.read(transactionsRepositoryProvider).fetchCategories();
});

final transactionsProvider = FutureProvider<List<TransactionModel>>((ref) async {
  return ref.read(transactionsRepositoryProvider).fetchTransactions();
});

class TransactionsRepository {
  TransactionsRepository(this._ref);

  final Ref _ref;

  SupabaseClient? get _client =>
      SupabaseConfig.isConfigured ? Supabase.instance.client : null;

  String? get _token => _ref.read(authSessionProvider)?.token;

  Future<List<CategoryModel>> fetchCategories() async {
    if (SupabaseConfig.demoMode) {
      return [..._ref.read(demoStoreProvider).categories];
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) return const [];

    final rows = await client.rpc<List<dynamic>>(
      'PR_TXN_Category_SelectByUser',
      params: {'p_token': token},
    );

    return rows
        .map((e) => CategoryModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<int> createCategory({
    required String name,
    required String kind,
  }) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      final id = store.nextId();
      store.categories.add(
        CategoryModel(
          id: id,
          userId: 1,
          name: name.trim(),
          kind: kind,
          icon: 'category',
          colorHex: '#607D8B',
          isDefault: false,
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
      'PR_TXN_Category_Insert',
      params: {
        'p_token': token,
        'p_categoryname': name.trim(),
        'p_categorykind': kind,
      },
    );
  }

  Future<List<TransactionModel>> fetchTransactions({int limit = 100}) async {
    if (SupabaseConfig.demoMode) {
      return [..._ref.read(demoStoreProvider).transactions.reversed];
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) return const [];

    final rows = await client.rpc<List<dynamic>>(
      'PR_TXN_Transaction_SelectByUser',
      params: {
        'p_token': token,
        'p_limit': limit,
      },
    );

    return rows
        .map((e) => TransactionModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<int> addTransaction({
    required int accountId,
    int? transferToAccountId,
    int? categoryId,
    int? tripId,
    required String kind,
    required double amount,
    required DateTime occurredAt,
    String? note,
    bool adjustBalance = true,
  }) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      final id = store.nextId();
      store.transactions.add(
        TransactionModel(
          id: id,
          userId: 1,
          accountId: accountId,
          transferToAccountId: transferToAccountId,
          categoryId: categoryId,
          tripId: tripId,
          kind: kind,
          amount: amount,
          occurredAt: occurredAt,
          note: note?.trim(),
        ),
      );
      if (adjustBalance) {
        if (kind == 'income') {
          store.adjustAccountBalance(accountId, amount);
        } else if (kind == 'expense') {
          store.adjustAccountBalance(accountId, -amount);
        } else if (kind == 'transfer' && transferToAccountId != null) {
          store.adjustAccountBalance(accountId, -amount);
          store.adjustAccountBalance(transferToAccountId, amount);
        }
      }
      return id;
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) {
      throw StateError('Sign in required.');
    }

    return client.rpc<int>(
      'PR_TXN_Transaction_Insert',
      params: {
        'p_token': token,
        'p_accountid': accountId,
        'p_transactionkind': kind,
        'p_amount': amount,
        'p_categoryid': categoryId,
        'p_transfertoaccountid': transferToAccountId,
        'p_tripid': tripId,
        'p_occurredat': occurredAt.toUtc().toIso8601String(),
        'p_note': note?.trim(),
        'p_adjustbalance': adjustBalance,
      },
    );
  }

  Future<void> deleteTransaction(TransactionModel tx) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      store.transactions.removeWhere((t) => t.id == tx.id);
      if (tx.kind == 'income') {
        store.adjustAccountBalance(tx.accountId, -tx.amount);
      } else if (tx.kind == 'expense') {
        store.adjustAccountBalance(tx.accountId, tx.amount);
      } else if (tx.kind == 'transfer' && tx.transferToAccountId != null) {
        store.adjustAccountBalance(tx.accountId, tx.amount);
        store.adjustAccountBalance(tx.transferToAccountId!, -tx.amount);
      }
      return;
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) {
      throw StateError('Sign in required.');
    }
    await client.rpc<bool>(
      'PR_TXN_Transaction_Delete',
      params: {'p_token': token, 'p_transactionid': tx.id},
    );
  }

  Future<void> updateTransaction({
    required TransactionModel oldTx,
    required int accountId,
    int? transferToAccountId,
    int? categoryId,
    required String kind,
    required double amount,
    required DateTime occurredAt,
    String? note,
  }) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      // Reverse old balance effect
      if (oldTx.kind == 'income') {
        store.adjustAccountBalance(oldTx.accountId, -oldTx.amount);
      } else if (oldTx.kind == 'expense') {
        store.adjustAccountBalance(oldTx.accountId, oldTx.amount);
      } else if (oldTx.kind == 'transfer' &&
          oldTx.transferToAccountId != null) {
        store.adjustAccountBalance(oldTx.accountId, oldTx.amount);
        store.adjustAccountBalance(oldTx.transferToAccountId!, -oldTx.amount);
      }
      // Update row
      final idx = store.transactions.indexWhere((t) => t.id == oldTx.id);
      if (idx >= 0) {
        store.transactions[idx] = TransactionModel(
          id: oldTx.id,
          userId: oldTx.userId,
          accountId: accountId,
          transferToAccountId: transferToAccountId,
          categoryId: categoryId,
          tripId: oldTx.tripId,
          kind: kind,
          amount: amount,
          occurredAt: occurredAt,
          note: note?.trim(),
        );
      }
      // Apply new balance effect
      if (kind == 'income') {
        store.adjustAccountBalance(accountId, amount);
      } else if (kind == 'expense') {
        store.adjustAccountBalance(accountId, -amount);
      } else if (kind == 'transfer' && transferToAccountId != null) {
        store.adjustAccountBalance(accountId, -amount);
        store.adjustAccountBalance(transferToAccountId, amount);
      }
      return;
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) {
      throw StateError('Sign in required.');
    }
    await client.rpc<bool>(
      'PR_TXN_Transaction_Update',
      params: {
        'p_token': token,
        'p_transactionid': oldTx.id,
        'p_accountid': accountId,
        'p_transactionkind': kind,
        'p_amount': amount,
        'p_categoryid': categoryId,
        'p_transfertoaccountid': transferToAccountId,
        'p_occurredat': occurredAt.toUtc().toIso8601String(),
        'p_note': note?.trim(),
      },
    );
  }
}
