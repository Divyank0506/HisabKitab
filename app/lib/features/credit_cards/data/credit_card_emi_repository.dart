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
}
