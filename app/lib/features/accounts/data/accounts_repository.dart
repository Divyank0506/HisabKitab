import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/demo/demo_store.dart';
import '../../auth/data/auth_repository.dart';
import '../domain/account_model.dart';

final accountsRepositoryProvider = Provider<AccountsRepository>((ref) {
  return AccountsRepository(ref);
});

final accountsProvider = FutureProvider<List<AccountModel>>((ref) async {
  return ref.read(accountsRepositoryProvider).fetchAccounts();
});

class AccountsRepository {
  AccountsRepository(this._ref);

  final Ref _ref;

  SupabaseClient? get _client =>
      SupabaseConfig.isConfigured ? Supabase.instance.client : null;

  String? get _token => _ref.read(authSessionProvider)?.token;

  Future<List<AccountModel>> fetchAccounts() async {
    if (SupabaseConfig.demoMode) {
      return [..._ref.read(demoStoreProvider).accounts];
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) return const [];

    final rows = await client.rpc<List<dynamic>>(
      'PR_ACC_Account_SelectByUser',
      params: {'p_token': token},
    );

    return rows
        .map((e) => AccountModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<int> createAccount({
    required String name,
    required String type,
    double initialBalance = 0,
    double? creditLimit,
    int? billingDay,
    int? dueDay,
  }) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      final id = store.nextId();
      store.accounts.add(
        AccountModel(
          id: id,
          userId: 1,
          name: name.trim(),
          type: type,
          balance: initialBalance,
          isActive: true,
          creditLimit: creditLimit,
          billingDay: billingDay,
          dueDay: dueDay,
        ),
      );
      return id;
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) {
      throw StateError('Sign in required to create an account.');
    }

    return client.rpc<int>(
      'PR_ACC_Account_Insert',
      params: {
        'p_token': token,
        'p_accountname': name.trim(),
        'p_accounttype': type,
        'p_balance': initialBalance,
        'p_creditlimit': creditLimit,
        'p_billingday': billingDay,
        'p_dueday': dueDay,
      },
    );
  }

  Future<void> updateAccount({
    required int accountId,
    required String name,
    required String type,
    double? balance,
    double? creditLimit,
    int? billingDay,
    int? dueDay,
  }) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      final idx = store.accounts.indexWhere((a) => a.id == accountId);
      if (idx >= 0) {
        final a = store.accounts[idx];
        store.accounts[idx] = AccountModel(
          id: a.id,
          userId: a.userId,
          name: name.trim(),
          type: type,
          balance: balance ?? a.balance,
          isActive: a.isActive,
          creditLimit: type == 'credit_card' ? creditLimit : null,
          billingDay: type == 'credit_card' ? billingDay : null,
          dueDay: type == 'credit_card' ? dueDay : null,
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
      'PR_ACC_Account_Update',
      params: {
        'p_token': token,
        'p_accountid': accountId,
        'p_accountname': name.trim(),
        'p_accounttype': type,
        'p_balance': balance,
        'p_creditlimit': type == 'credit_card' ? creditLimit : null,
        'p_billingday': type == 'credit_card' ? billingDay : null,
        'p_dueday': type == 'credit_card' ? dueDay : null,
      },
    );
  }

  Future<int> getAccountUsageCount(int accountId) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      final txCount = store.transactions
          .where((t) => t.accountId == accountId || t.transferToAccountId == accountId)
          .length;
      final ldgCount =
          store.ledgers.where((l) => l.accountId == accountId).length;
      final payCount =
          store.ledgerPayments.where((p) => p.accountId == accountId).length;
      return txCount + ldgCount + payCount;
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) {
      throw StateError('Sign in required.');
    }
    return client.rpc<int>(
      'PR_ACC_Account_GetUsageCount',
      params: {
        'p_token': token,
        'p_accountid': accountId,
      },
    );
  }

  Future<void> deleteAccount(
    int accountId, {
    bool forceDelete = false,
  }) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      if (forceDelete) {
        store.transactions.removeWhere(
          (t) => t.accountId == accountId || t.transferToAccountId == accountId,
        );
        store.ledgerPayments.removeWhere((p) => p.accountId == accountId);
        store.ledgers.removeWhere((l) => l.accountId == accountId);
      }
      store.accounts.removeWhere((a) => a.id == accountId);
      return;
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) {
      throw StateError('Sign in required.');
    }
    await client.rpc<bool>(
      'PR_ACC_Account_Delete',
      params: {
        'p_token': token,
        'p_accountid': accountId,
        'p_forcedelete': forceDelete,
      },
    );
  }
}
