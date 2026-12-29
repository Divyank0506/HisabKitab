import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../../auth/data/auth_repository.dart';
import '../domain/credit_card_emi_model.dart';

final creditCardEmiRepositoryProvider =
    Provider<CreditCardEmiRepository>((ref) {
  return CreditCardEmiRepository(ref);
});

final creditCardEmisProvider =
    FutureProvider<List<CreditCardEmiModel>>((ref) async {
  return ref.read(creditCardEmiRepositoryProvider).fetchEmis();
});

final creditCardEmiInstallmentsProvider =
    FutureProvider.family<List<CreditCardEmiInstallmentModel>, int>(
  (ref, emiId) async {
    return ref
        .read(creditCardEmiRepositoryProvider)
        .fetchInstallments(emiId);
  },
);

class CreditCardEmiRepository {
  CreditCardEmiRepository(this._ref);

  final Ref _ref;

  SupabaseClient? get _client =>
      SupabaseConfig.isConfigured ? Supabase.instance.client : null;

  String? get _token => _ref.read(authSessionProvider)?.token;

  Future<List<CreditCardEmiModel>> fetchEmis() async {
    if (SupabaseConfig.demoMode) return const [];
    final client = _client;
    final token = _token;
    if (client == null || token == null) return const [];

    final rows = await client.rpc<List<dynamic>>(
      'PR_CRD_CreditCardEmi_SelectByUser',
      params: {'p_token': token},
    );
    return rows
        .map((e) => CreditCardEmiModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<int> createEmi({
    required int accountId,
    required String title,
    required double principalAmount,
    required double monthlyAmount,
    required int tenureMonths,
    double interestAndGstPerMonth = 0,
    double processingFee = 0,
    int paidMonths = 0,
    required DateTime startDate,
    bool isForFriend = false,
    String? personName,
    String? note,
  }) async {
    final client = _client;
    final token = _token;
    if (client == null || token == null) {
      throw StateError('Sign in required.');
    }
    return client.rpc<int>(
      'PR_CRD_CreditCardEmi_Insert',
      params: {
        'p_token': token,
        'p_accountid': accountId,
        'p_title': title.trim(),
        'p_principalamount': principalAmount,
        'p_monthlyamount': monthlyAmount,
        'p_tenuremonths': tenureMonths,
        'p_interestandgstpermonth': interestAndGstPerMonth,
        'p_processingfee': processingFee,
        'p_paidmonths': paidMonths,
        'p_startdate': startDate.toIso8601String().split('T').first,
        'p_isforfriend': isForFriend,
        'p_personname': personName?.trim(),
        'p_note': note?.trim(),
      },
    );
  }

  Future<void> markInstallmentPaid(int emiId) async {
    final client = _client;
    final token = _token;
    if (client == null || token == null) {
      throw StateError('Sign in required.');
    }
    await client.rpc<bool>(
      'PR_CRD_CreditCardEmi_MarkPaid',
      params: {
        'p_token': token,
        'p_creditcardemiid': emiId,
      },
    );
  }

  Future<void> deleteEmi(int emiId) async {
    final client = _client;
    final token = _token;
    if (client == null || token == null) {
      throw StateError('Sign in required.');
    }
    await client.rpc<bool>(
      'PR_CRD_CreditCardEmi_Delete',
      params: {
        'p_token': token,
        'p_creditcardemiid': emiId,
      },
    );
  }

  Future<List<CreditCardEmiInstallmentModel>> fetchInstallments(
    int emiId,
  ) async {
    if (SupabaseConfig.demoMode) return const [];
    final client = _client;
    final token = _token;
    if (client == null || token == null) return const [];

    final rows = await client.rpc<List<dynamic>>(
      'PR_CRD_CreditCardEmiInstallment_SelectByEmi',
      params: {
        'p_token': token,
        'p_creditcardemiid': emiId,
      },
    );
    return rows
        .map(
          (e) =>
              CreditCardEmiInstallmentModel.fromJson(e as Map<String, dynamic>),
        )
        .toList();
  }

  Future<int> upsertInstallment({
    required int emiId,
    required int monthNumber,
    required DateTime dueDate,
    required double principalAmount,
    required double interestAmount,
    required double gstAmount,
    required double otherFees,
    String? note,
    int? installmentId,
  }) async {
    final client = _client;
    final token = _token;
    if (client == null || token == null) {
      throw StateError('Sign in required.');
    }
    return client.rpc<int>(
      'PR_CRD_CreditCardEmiInstallment_Upsert',
      params: {
        'p_token': token,
        'p_creditcardemiid': emiId,
        'p_monthnumber': monthNumber,
        'p_duedate': dueDate.toIso8601String().split('T').first,
        'p_principalamount': principalAmount,
        'p_interestamount': interestAmount,
        'p_gstamount': gstAmount,
        'p_otherfees': otherFees,
        'p_note': note?.trim(),
        'p_installmentid': installmentId,
      },
    );
  }

  Future<void> toggleInstallmentPaid(int installmentId, bool isPaid) async {
    final client = _client;
    final token = _token;
    if (client == null || token == null) {
      throw StateError('Sign in required.');
    }
    await client.rpc<bool>(
      'PR_CRD_CreditCardEmiInstallment_TogglePaid',
      params: {
        'p_token': token,
        'p_installmentid': installmentId,
        'p_ispaid': isPaid,
      },
    );
  }

  Future<void> deleteInstallment(int installmentId) async {
    final client = _client;
    final token = _token;
    if (client == null || token == null) {
      throw StateError('Sign in required.');
    }
    await client.rpc<bool>(
      'PR_CRD_CreditCardEmiInstallment_Delete',
      params: {
        'p_token': token,
        'p_installmentid': installmentId,
      },
    );
  }
}
