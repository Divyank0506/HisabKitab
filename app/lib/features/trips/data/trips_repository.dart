import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/demo/demo_store.dart';
import '../../auth/data/auth_repository.dart';
import '../../person_ledger/domain/person_ledger_model.dart';
import '../domain/trip_model.dart';

final tripsRepositoryProvider = Provider<TripsRepository>((ref) {
  return TripsRepository(ref);
});

final tripsProvider = FutureProvider<List<TripModel>>((ref) async {
  return ref.read(tripsRepositoryProvider).fetchTrips();
});

final tripDetailProvider =
    FutureProvider.family<TripDetailBundle?, int>((ref, tripId) async {
  return ref.read(tripsRepositoryProvider).fetchTripDetail(tripId);
});

class TripsRepository {
  TripsRepository(this._ref);

  final Ref _ref;

  SupabaseClient? get _client =>
      SupabaseConfig.isConfigured ? Supabase.instance.client : null;

  String? get _token => _ref.read(authSessionProvider)?.token;

  Future<List<TripModel>> fetchTrips() async {
    if (SupabaseConfig.demoMode) {
      return [..._ref.read(demoStoreProvider).trips];
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) return const [];

    final rows = await client.rpc<List<dynamic>>(
      'PR_TRP_Trip_SelectByUser',
      params: {'p_token': token},
    );

    return rows
        .map((e) => TripModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<TripDetailBundle?> fetchTripDetail(int tripId) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      final trip = store.trips.where((t) => t.id == tripId).firstOrNull;
      if (trip == null) return null;
      final expenses = store.tripExpenses.where((e) => e.tripId == tripId).toList();
      final expIds = {for (final e in expenses) e.id};
      return TripDetailBundle(
        trip: trip,
        members: store.tripMembers.where((m) => m.tripId == tripId).toList(),
        advances: store.tripAdvances.where((a) => a.tripId == tripId).toList(),
        expenses: expenses,
        splits: store.tripSplits.where((s) => expIds.contains(s.tripExpenseId)).toList(),
      );
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) return null;

    final tripRows = await client.rpc<List<dynamic>>(
      'PR_TRP_Trip_SelectByID',
      params: {'p_token': token, 'p_tripid': tripId},
    );
    if (tripRows.isEmpty) return null;

    final memberRows = await client.rpc<List<dynamic>>(
      'PR_TRP_TripMember_SelectByTrip',
      params: {'p_token': token, 'p_tripid': tripId},
    );
    final advanceRows = await client.rpc<List<dynamic>>(
      'PR_TRP_TripAdvance_SelectByTrip',
      params: {'p_token': token, 'p_tripid': tripId},
    );
    final expenseRows = await client.rpc<List<dynamic>>(
      'PR_TRP_TripExpense_SelectByTrip',
      params: {'p_token': token, 'p_tripid': tripId},
    );
    final splitRows = await client.rpc<List<dynamic>>(
      'PR_TRP_TripExpenseSplit_SelectByTrip',
      params: {'p_token': token, 'p_tripid': tripId},
    );

    return TripDetailBundle(
      trip: TripModel.fromJson(tripRows.first as Map<String, dynamic>),
      members: memberRows
          .map((e) => TripMemberModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      advances: advanceRows
          .map((e) => TripAdvanceModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      expenses: expenseRows
          .map((e) => TripExpenseModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      splits: splitRows
          .map((e) => TripExpenseSplitModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Future<int> createTrip({
    required String name,
    String? destination,
    required DateTime startDate,
    DateTime? endDate,
    required bool isGroupTrip,
    double? budget,
    List<String> otherMemberNames = const [],
  }) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      final tripId = store.nextId();
      store.trips.insert(
        0,
        TripModel(
          id: tripId,
          userId: 1,
          name: name.trim(),
          destination: destination?.trim(),
          startDate: startDate,
          endDate: endDate,
          isGroupTrip: isGroupTrip,
          budget: budget,
          status: 'active',
        ),
      );
      store.tripMembers.add(TripMemberModel(id: store.nextId(), tripId: tripId, memberName: 'You', isSelf: true));
      for (final m in otherMemberNames) {
        if (m.trim().isNotEmpty) {
          store.tripMembers.add(TripMemberModel(id: store.nextId(), tripId: tripId, memberName: m.trim(), isSelf: false));
        }
      }
      return tripId;
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) {
      throw StateError('Sign in required.');
    }

    return client.rpc<int>(
      'PR_TRP_Trip_Insert',
      params: {
        'p_token': token,
        'p_tripname': name.trim(),
        'p_destination': destination?.trim(),
        'p_startdate': startDate.toIso8601String().split('T').first,
        'p_enddate': endDate?.toIso8601String().split('T').first,
        'p_isgrouptrip': isGroupTrip,
        'p_budget': budget,
        'p_othermembernames': otherMemberNames,
      },
    );
  }

  Future<int> addAdvance({
    required int tripId,
    required int memberId,
    int? receivedIntoAccountId,
    required double amount,
    String? note,
  }) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      final id = store.nextId();
      store.tripAdvances.insert(
        0,
        TripAdvanceModel(
          id: id,
          tripId: tripId,
          memberId: memberId,
          accountId: receivedIntoAccountId,
          amount: amount,
          receivedAt: DateTime.now(),
          note: note?.trim(),
        ),
      );
      if (receivedIntoAccountId != null) {
        store.adjustAccountBalance(receivedIntoAccountId, amount);
      }
      return id;
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) {
      throw StateError('Sign in required.');
    }

    return client.rpc<int>(
      'PR_TRP_TripAdvance_Insert',
      params: {
        'p_token': token,
        'p_tripid': tripId,
        'p_tripmemberid': memberId,
        'p_amount': amount,
        'p_accountid': receivedIntoAccountId,
        'p_note': note?.trim(),
      },
    );
  }

  Future<int> addTripExpense({
    required int tripId,
    required TripMemberModel paidByMember,
    int? accountId,
    int? categoryId,
    required String description,
    required double amount,
    required String splitType,
    required Map<int, double> memberShares,
    required DateTime occurredAt,
  }) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      final expId = store.nextId();
      store.tripExpenses.insert(
        0,
        TripExpenseModel(
          id: expId,
          tripId: tripId,
          paidByMemberId: paidByMember.id,
          accountId: accountId,
          categoryId: categoryId,
          description: description.trim(),
          amount: amount,
          splitType: splitType,
          occurredAt: occurredAt,
        ),
      );
      for (final e in memberShares.entries) {
        store.tripSplits.add(
          TripExpenseSplitModel(
            id: store.nextId(),
            tripExpenseId: expId,
            memberId: e.key,
            shareAmount: e.value,
            settledAmount: 0,
            isSettled: false,
          ),
        );
      }
      if (paidByMember.isSelf && accountId != null) {
        store.adjustAccountBalance(accountId, -amount);
      }
      return expId;
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) {
      throw StateError('Sign in required.');
    }

    final sharesPayload = [
      for (final entry in memberShares.entries)
        {
          'TripMemberID': entry.key,
          'ShareAmount': entry.value,
        },
    ];

    return client.rpc<int>(
      'PR_TRP_TripExpense_Insert',
      params: {
        'p_token': token,
        'p_tripid': tripId,
        'p_paidbytripmemberid': paidByMember.id,
        'p_description': description.trim(),
        'p_amount': amount,
        'p_splittype': splitType,
        'p_accountid': accountId,
        'p_categoryid': categoryId,
        'p_membershares': sharesPayload,
        'p_occurredat': occurredAt.toUtc().toIso8601String(),
      },
    );
  }

  Future<void> markTripSettled({
    required TripDetailBundle bundle,
    required bool exportUnpaidToPersonLedger,
    int? defaultAccountId,
  }) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      if (exportUnpaidToPersonLedger && defaultAccountId != null) {
        for (final t in bundle.computeSettlements()) {
          if (t.toMember.isSelf || t.fromMember.isSelf) {
            store.ledgers.insert(
              0,
              PersonLedgerModel(
                id: store.nextId(),
                userId: 1,
                personName: t.toMember.isSelf ? t.fromMember.memberName : t.toMember.memberName,
                direction: t.toMember.isSelf ? 'lent_to_them' : 'holding_for_them',
                principalAmount: t.amount,
                settledAmount: 0,
                accountId: defaultAccountId,
                occurredAt: DateTime.now(),
                status: 'open',
                note: 'Trip settlement: ${bundle.trip.name}',
              ),
            );
          }
        }
      }
      final idx = store.trips.indexWhere((t) => t.id == bundle.trip.id);
      if (idx >= 0) {
        final t = store.trips[idx];
        store.trips[idx] = TripModel(
          id: t.id,
          userId: t.userId,
          name: t.name,
          destination: t.destination,
          startDate: t.startDate,
          endDate: t.endDate,
          isGroupTrip: t.isGroupTrip,
          budget: t.budget,
          status: 'settled',
          note: t.note,
        );
      }
      return;
    }
    final client = _client;
    final token = _token;
    if (client == null || token == null) {
      throw StateError('Sign in required.');
    }

    if (exportUnpaidToPersonLedger && defaultAccountId != null) {
      final settlements = bundle.computeSettlements();
      for (final t in settlements) {
        if (t.toMember.isSelf) {
          await client.rpc<int>(
            'PR_LDG_PersonLedger_Insert',
            params: {
              'p_token': token,
              'p_personname': t.fromMember.memberName,
              'p_direction': 'lent_to_them',
              'p_principalamount': t.amount,
            'p_accountid': defaultAccountId,
            'p_note': 'Trip settlement: ${bundle.trip.name}',
            'p_adjustbalance': false,
          },
        );
      } else if (t.fromMember.isSelf) {
        await client.rpc<int>(
          'PR_LDG_PersonLedger_Insert',
          params: {
            'p_token': token,
            'p_personname': t.toMember.memberName,
            'p_direction': 'holding_for_them',
            'p_principalamount': t.amount,
            'p_accountid': defaultAccountId,
            'p_note': 'Trip settlement owed: ${bundle.trip.name}',
            'p_adjustbalance': false,
          },
        );
      }
    }
  }

  await client.rpc<bool>(
    'PR_TRP_Trip_Settle',
    params: {'p_token': token, 'p_tripid': bundle.trip.id},
  );
}

  Future<int> addMember({
    required int tripId,
    required String memberName,
  }) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      final id = store.nextId();
      store.tripMembers.add(
        TripMemberModel(
          id: id,
          tripId: tripId,
          memberName: memberName.trim(),
          isSelf: false,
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
      'PR_TRP_TripMember_Insert',
      params: {
        'p_token': token,
        'p_tripid': tripId,
        'p_membername': memberName.trim(),
      },
    );
  }

  Future<void> reopenTrip(int tripId) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      final idx = store.trips.indexWhere((t) => t.id == tripId);
      if (idx >= 0) {
        final t = store.trips[idx];
        store.trips[idx] = TripModel(
          id: t.id,
          userId: t.userId,
          name: t.name,
          destination: t.destination,
          startDate: t.startDate,
          endDate: t.endDate,
          isGroupTrip: t.isGroupTrip,
          budget: t.budget,
          status: 'active',
          note: t.note,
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
      'PR_TRP_Trip_Reopen',
      params: {'p_token': token, 'p_tripid': tripId},
    );
  }

  Future<void> updateTrip({
    required TripModel trip,
    required String name,
    String? destination,
    double? budget,
    required DateTime startDate,
  }) async {
    if (SupabaseConfig.demoMode) {
      final store = _ref.read(demoStoreProvider);
      final idx = store.trips.indexWhere((t) => t.id == trip.id);
      if (idx >= 0) {
        store.trips[idx] = TripModel(
          id: trip.id,
          userId: trip.userId,
          name: name.trim(),
          destination: destination?.trim().isEmpty == true
              ? null
              : destination?.trim(),
          startDate: startDate,
          endDate: trip.endDate,
          isGroupTrip: trip.isGroupTrip,
          budget: budget,
          status: trip.status,
          note: trip.note,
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
      'PR_TRP_Trip_Update',
      params: {
        'p_token': token,
        'p_tripid': trip.id,
        'p_tripname': name.trim(),
        'p_destination': destination?.trim(),
        'p_budget': budget,
        'p_startdate': startDate.toIso8601String().split('T').first,
      },
    );
  }
}
