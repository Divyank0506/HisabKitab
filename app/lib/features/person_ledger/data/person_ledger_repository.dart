import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/demo/demo_store.dart';
import '../../auth/data/auth_repository.dart';
import '../domain/person_ledger_model.dart';

final personLedgerRepositoryProvider = Provider<PersonLedgerRepository>((ref) {
  return PersonLedgerRepository(ref);
});

final personLedgersProvider = FutureProvider<List<PersonLedgerModel>>((ref) async {
  return ref.read(personLedgerRepositoryProvider).fetchLedgers();
});

final personLedgerPaymentsProvider =
    FutureProvider.family<List<PersonLedgerPaymentModel>, int>((ref, ledgerId) async {
  return ref.read(personLedgerRepositoryProvider).fetchPayments(ledgerId);
});

class PersonLedgerRepository {
  PersonLedgerRepository(this._ref);

  final Ref _ref;

  SupabaseClient? get _client =>
      SupabaseConfig.isConfigured ? Supabase.instance.client : null;

  String? get _token => _ref.read(authSessionProvider)?.token;

  Future<List<PersonLedgerModel>> fetchLedgers() async {
    if (SupabaseConfig.demoMode) {
      return [..._ref.read(demoStoreProvider).ledgers];
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) return const [];

    final rows = await client.rpc<List<dynamic>>(
      'PR_LDG_PersonLedger_SelectByUser',
      params: {'p_token': token},
    );

    return rows
        .map((e) => PersonLedgerModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<int> createLedger({
    required String personName,
    String? phone,
    required String direction,
    required double principalAmount,
    required int accountId,
    required DateTime occurredAt,
    DateTime? dueDate,
    String? note,
  }) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      final id = store.nextId();
      store.ledgers.insert(
        0,
        PersonLedgerModel(
          id: id,
          userId: 1,
          personName: personName.trim(),
          phone: phone?.trim(),
          direction: direction,
          principalAmount: principalAmount,
          settledAmount: 0,
          accountId: accountId,
          occurredAt: occurredAt,
          dueDate: dueDate,
          status: 'open',
          note: note?.trim(),
        ),
      );
      store.adjustAccountBalance(
        accountId,
        direction == 'holding_for_them' ? principalAmount : -principalAmount,
      );
      return id;
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) {
      throw StateError('Sign in required.');
    }

    return client.rpc<int>(
      'PR_LDG_PersonLedger_Insert',
      params: {
        'p_token': token,
        'p_personname': personName.trim(),
        'p_direction': direction,
        'p_principalamount': principalAmount,
        'p_accountid': accountId,
        'p_phonenumber': phone?.trim(),
        'p_occurredat': occurredAt.toUtc().toIso8601String(),
        'p_duedate': dueDate?.toIso8601String().split('T').first,
        'p_note': note?.trim(),
        'p_adjustbalance': true,
      },
    );
  }

  Future<List<PersonLedgerPaymentModel>> fetchPayments(int ledgerId) async {
    if (SupabaseConfig.demoMode) {
      return _ref
          .read(demoStoreProvider)
          .ledgerPayments
          .where((p) => p.ledgerId == ledgerId)
          .toList();
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) return const [];

    final rows = await client.rpc<List<dynamic>>(
      'PR_LDG_PersonLedgerPayment_SelectByLedger',
      params: {'p_token': token, 'p_personledgerid': ledgerId},
    );

    return rows
        .map((e) => PersonLedgerPaymentModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<int> recordSettlement({
    required PersonLedgerModel ledger,
    required int accountId,
    required double amount,
    String? note,
  }) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      final idx = store.ledgers.indexWhere((l) => l.id == ledger.id);
      final payId = store.nextId();
      if (idx >= 0) {
        final newSettled = ledger.settledAmount + amount;
        store.ledgers[idx] = PersonLedgerModel(
          id: ledger.id,
          userId: ledger.userId,
          personName: ledger.personName,
          phone: ledger.phone,
          direction: ledger.direction,
          principalAmount: ledger.principalAmount,
          settledAmount: newSettled,
          accountId: ledger.accountId,
          occurredAt: ledger.occurredAt,
          dueDate: ledger.dueDate,
          status: newSettled >= ledger.principalAmount ? 'settled' : 'partial',
          note: ledger.note,
        );
        store.ledgerPayments.insert(
          0,
          PersonLedgerPaymentModel(
            id: payId,
            ledgerId: ledger.id,
            accountId: accountId,
            amount: amount,
            paidAt: DateTime.now(),
            note: note?.trim(),
          ),
        );
        store.adjustAccountBalance(
          accountId,
          ledger.isHoldingForThem ? -amount : amount,
        );
      }
      return payId;
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) {
      throw StateError('Sign in required.');
    }

    return client.rpc<int>(
      'PR_LDG_PersonLedgerPayment_Insert',
      params: {
        'p_token': token,
        'p_personledgerid': ledger.id,
        'p_accountid': accountId,
        'p_amount': amount,
        'p_note': note?.trim(),
      },
    );
  }

  Future<void> updateLedger({
    required PersonLedgerModel ledger,
    required String personName,
    required String direction,
    required double principalAmount,
    required int accountId,
    String? phone,
    required DateTime occurredAt,
    DateTime? dueDate,
    String? note,
  }) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      final idx = store.ledgers.indexWhere((l) => l.id == ledger.id);
      if (idx >= 0) {
        final oldDelta = ledger.isHoldingForThem
            ? ledger.principalAmount
            : -ledger.principalAmount;
        final newDelta =
            direction == 'holding_for_them' ? principalAmount : -principalAmount;
        store.adjustAccountBalance(ledger.accountId, -oldDelta);
        store.adjustAccountBalance(accountId, newDelta);
        final status = ledger.settledAmount >= principalAmount
            ? 'settled'
            : (ledger.settledAmount > 0 ? 'partial' : 'open');
        store.ledgers[idx] = PersonLedgerModel(
          id: ledger.id,
          userId: ledger.userId,
          personName: personName.trim(),
          phone: phone?.trim().isEmpty == true ? null : phone?.trim(),
          direction: direction,
          principalAmount: principalAmount,
          settledAmount: ledger.settledAmount,
          accountId: accountId,
          occurredAt: occurredAt,
          dueDate: dueDate,
          status: status,
          note: note?.trim().isEmpty == true ? null : note?.trim(),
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
      'PR_LDG_PersonLedger_Update',
      params: {
        'p_token': token,
        'p_personledgerid': ledger.id,
        'p_personname': personName.trim(),
        'p_direction': direction,
        'p_principalamount': principalAmount,
        'p_accountid': accountId,
        'p_phonenumber': phone?.trim(),
        'p_occurredat': occurredAt.toUtc().toIso8601String(),
        'p_duedate': dueDate?.toIso8601String().split('T').first,
        'p_note': note?.trim(),
      },
    );
  }

  Future<int> addTopUp({
    required PersonLedgerModel ledger,
    required int accountId,
    required double amount,
    required DateTime paidAt,
    String? note,
  }) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      final payId = store.nextId();
      store.ledgerPayments.add(
        PersonLedgerPaymentModel(
          id: payId,
          ledgerId: ledger.id,
          accountId: accountId,
          amount: amount,
          paidAt: paidAt,
          note: note?.trim(),
          entryKind: 'topup',
        ),
      );
      final idx = store.ledgers.indexWhere((l) => l.id == ledger.id);
      if (idx >= 0) {
        final newPrincipal = ledger.principalAmount + amount;
        store.ledgers[idx] = PersonLedgerModel(
          id: ledger.id,
          userId: ledger.userId,
          personName: ledger.personName,
          phone: ledger.phone,
          direction: ledger.direction,
          principalAmount: newPrincipal,
          settledAmount: ledger.settledAmount,
          accountId: ledger.accountId,
          occurredAt: ledger.occurredAt,
          dueDate: ledger.dueDate,
          status: ledger.settledAmount > 0 ? 'partial' : 'open',
          note: ledger.note,
        );
        store.adjustAccountBalance(
          accountId,
          ledger.isHoldingForThem ? amount : -amount,
        );
      }
      return payId;
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) {
      throw StateError('Sign in required.');
    }
    return client.rpc<int>(
      'PR_LDG_PersonLedgerPayment_AddTopUp',
      params: {
        'p_token': token,
        'p_personledgerid': ledger.id,
        'p_accountid': accountId,
        'p_amount': amount,
        'p_paidat': paidAt.toUtc().toIso8601String(),
        'p_note': note?.trim(),
      },
    );
  }

  Future<void> updatePayment({
    required PersonLedgerModel ledger,
    required PersonLedgerPaymentModel payment,
    required int accountId,
    required double amount,
    required DateTime paidAt,
    String? note,
  }) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      final pIdx = store.ledgerPayments.indexWhere((p) => p.id == payment.id);
      if (pIdx >= 0) {
        final isTopUp = payment.isTopUp;
        final oldDelta = isTopUp
            ? (ledger.isHoldingForThem ? payment.amount : -payment.amount)
            : (ledger.isHoldingForThem ? -payment.amount : payment.amount);
        final newDelta = isTopUp
            ? (ledger.isHoldingForThem ? amount : -amount)
            : (ledger.isHoldingForThem ? -amount : amount);
        store.adjustAccountBalance(payment.accountId, -oldDelta);
        store.adjustAccountBalance(accountId, newDelta);
        store.ledgerPayments[pIdx] = PersonLedgerPaymentModel(
          id: payment.id,
          ledgerId: payment.ledgerId,
          accountId: accountId,
          amount: amount,
          paidAt: paidAt,
          note: note?.trim().isEmpty == true ? null : note?.trim(),
          entryKind: payment.entryKind,
        );
        final lIdx = store.ledgers.indexWhere((l) => l.id == ledger.id);
        if (lIdx >= 0) {
          final newPrincipal = isTopUp
              ? (ledger.principalAmount - payment.amount + amount)
              : ledger.principalAmount;
          final newSettled = isTopUp
              ? ledger.settledAmount
              : (ledger.settledAmount - payment.amount + amount)
                  .clamp(0.0, newPrincipal);
          final status = newSettled >= newPrincipal
              ? 'settled'
              : (newSettled > 0 ? 'partial' : 'open');
          store.ledgers[lIdx] = PersonLedgerModel(
            id: ledger.id,
            userId: ledger.userId,
            personName: ledger.personName,
            phone: ledger.phone,
            direction: ledger.direction,
            principalAmount: newPrincipal,
            settledAmount: newSettled,
            accountId: ledger.accountId,
            occurredAt: ledger.occurredAt,
            dueDate: ledger.dueDate,
            status: status,
            note: ledger.note,
          );
        }
      }
      return;
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) {
      throw StateError('Sign in required.');
    }
    await client.rpc<bool>(
      'PR_LDG_PersonLedgerPayment_Update',
      params: {
        'p_token': token,
        'p_personledgerpaymentid': payment.id,
        'p_accountid': accountId,
        'p_amount': amount,
        'p_paidat': paidAt.toUtc().toIso8601String(),
        'p_note': note?.trim(),
      },
    );
  }

  Future<void> deletePayment({
    required PersonLedgerModel ledger,
    required PersonLedgerPaymentModel payment,
  }) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      final delta = ledger.isHoldingForThem ? -payment.amount : payment.amount;
      store.adjustAccountBalance(payment.accountId, -delta);
      store.ledgerPayments.removeWhere((p) => p.id == payment.id);
      final lIdx = store.ledgers.indexWhere((l) => l.id == ledger.id);
      if (lIdx >= 0) {
        final newSettled =
            (ledger.settledAmount - payment.amount).clamp(0.0, ledger.principalAmount);
        final status = newSettled >= ledger.principalAmount
            ? 'settled'
            : (newSettled > 0 ? 'partial' : 'open');
        store.ledgers[lIdx] = PersonLedgerModel(
          id: ledger.id,
          userId: ledger.userId,
          personName: ledger.personName,
          phone: ledger.phone,
          direction: ledger.direction,
          principalAmount: ledger.principalAmount,
          settledAmount: newSettled,
          accountId: ledger.accountId,
          occurredAt: ledger.occurredAt,
          dueDate: ledger.dueDate,
          status: status,
          note: ledger.note,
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
      'PR_LDG_PersonLedgerPayment_Delete',
      params: {
        'p_token': token,
        'p_personledgerpaymentid': payment.id,
      },
    );
  }

  Future<void> deleteLedger(PersonLedgerModel ledger) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      final payments = store.ledgerPayments
          .where((p) => p.ledgerId == ledger.id)
          .toList();
      double topUpTotal = 0;
      for (final p in payments) {
        final delta = p.isTopUp
            ? (ledger.isHoldingForThem ? p.amount : -p.amount)
            : (ledger.isHoldingForThem ? -p.amount : p.amount);
        if (p.isTopUp) topUpTotal += p.amount;
        store.adjustAccountBalance(p.accountId, -delta);
      }
      final basePrincipal =
          (ledger.principalAmount - topUpTotal).clamp(0.0, ledger.principalAmount);
      if (basePrincipal > 0) {
        final delta =
            ledger.isHoldingForThem ? basePrincipal : -basePrincipal;
        store.adjustAccountBalance(ledger.accountId, -delta);
      }
      store.ledgerPayments.removeWhere((p) => p.ledgerId == ledger.id);
      store.ledgers.removeWhere((l) => l.id == ledger.id);
      return;
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) {
      throw StateError('Sign in required.');
    }
    await client.rpc<bool>(
      'PR_LDG_PersonLedger_Delete',
      params: {
        'p_token': token,
        'p_personledgerid': ledger.id,
      },
    );
  }
}
