import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/accounts/domain/account_model.dart';
import '../../features/investments/domain/investment_model.dart';
import '../../features/person_ledger/domain/person_ledger_model.dart';
import '../../features/transactions/domain/category_model.dart';
import '../../features/transactions/domain/transaction_model.dart';
import '../../features/trips/domain/trip_model.dart';

final demoStoreProvider = Provider<DemoStore>((ref) => DemoStore());

/// In-memory stateful store used ONLY when `--dart-define=DEMO_MODE=true`.
class DemoStore {
  DemoStore() {
    _seed();
  }

  int _nextId = 100;
  int nextId() => _nextId++;

  final List<AccountModel> accounts = [];
  final List<CategoryModel> categories = [];
  final List<TransactionModel> transactions = [];
  final List<PersonLedgerModel> ledgers = [];
  final List<PersonLedgerPaymentModel> ledgerPayments = [];
  final List<InvestmentModel> investments = [];
  final List<InvestmentTransactionModel> investmentTransactions = [];
  final List<TripModel> trips = [];
  final List<TripMemberModel> tripMembers = [];
  final List<TripAdvanceModel> tripAdvances = [];
  final List<TripExpenseModel> tripExpenses = [];
  final List<TripExpenseSplitModel> tripSplits = [];

  void _seed() {
    final now = DateTime.now();

    accounts.addAll(const [
      AccountModel(id: 1, userId: 1, name: 'Cash', type: 'cash', balance: 10000, isActive: true),
      AccountModel(id: 2, userId: 1, name: 'Bank Account', type: 'bank', balance: 50000, isActive: true),
      AccountModel(id: 3, userId: 1, name: 'UPI', type: 'upi', balance: 3500, isActive: true),
      AccountModel(id: 4, userId: 1, name: 'Shop Cashbox', type: 'cash', balance: 15000, isActive: true),
      AccountModel(id: 5, userId: 1, name: 'Share Market Wallet', type: 'broker', balance: 25000, isActive: true),
    ]);

    categories.addAll(const [
      CategoryModel(id: 1, userId: 1, name: 'Salary', kind: 'income', icon: 'work', colorHex: '#2E7D32', isDefault: true),
      CategoryModel(id: 2, userId: 1, name: 'Shop Income', kind: 'income', icon: 'storefront', colorHex: '#00897B', isDefault: true),
      CategoryModel(id: 3, userId: 1, name: 'Cashback', kind: 'income', icon: 'redeem', colorHex: '#00ACC1', isDefault: true),
      CategoryModel(id: 4, userId: 1, name: 'Bills', kind: 'expense', icon: 'receipt_long', colorHex: '#E53935', isDefault: true),
      CategoryModel(id: 5, userId: 1, name: 'Travelling', kind: 'expense', icon: 'directions_car', colorHex: '#1E88E5', isDefault: true),
      CategoryModel(id: 6, userId: 1, name: 'Food', kind: 'expense', icon: 'restaurant', colorHex: '#FB8C00', isDefault: true),
      CategoryModel(id: 7, userId: 1, name: 'Movie', kind: 'expense', icon: 'movie', colorHex: '#8E24AA', isDefault: true),
    ]);

    transactions.addAll([
      TransactionModel(id: 1, userId: 1, accountId: 2, categoryId: 1, kind: 'income', amount: 50000, occurredAt: now, note: 'Monthly salary'),
      TransactionModel(id: 2, userId: 1, accountId: 4, categoryId: 2, kind: 'income', amount: 15000, occurredAt: now, note: 'Shop sales'),
      TransactionModel(id: 3, userId: 1, accountId: 3, categoryId: 3, kind: 'income', amount: 150, occurredAt: now, note: 'UPI cashback'),
      TransactionModel(id: 4, userId: 1, accountId: 1, categoryId: 6, kind: 'expense', amount: 1200, occurredAt: now, note: 'Dinner'),
    ]);

    ledgers.addAll([
      PersonLedgerModel(id: 1, userId: 1, personName: 'Ramesh', direction: 'holding_for_them', principalAmount: 5000, settledAmount: 0, accountId: 1, occurredAt: now, status: 'open', note: 'Sachavva mate'),
      PersonLedgerModel(id: 2, userId: 1, personName: 'Suresh', direction: 'lent_to_them', principalAmount: 2000, settledAmount: 0, accountId: 2, occurredAt: now, status: 'open'),
    ]);

    investments.addAll(const [
      InvestmentModel(id: 1, userId: 1, assetType: 'stock', symbol: 'TCS', name: 'Tata Consultancy Services', currentPrice: 3600),
      InvestmentModel(id: 2, userId: 1, assetType: 'sip', name: 'Nifty 50 Index SIP', currentPrice: 120),
      InvestmentModel(id: 3, userId: 1, assetType: 'gold', name: '24K Digital Gold', currentPrice: 7800),
    ]);

    investmentTransactions.addAll([
      InvestmentTransactionModel(id: 1, investmentId: 1, accountId: 5, txType: 'buy', quantity: 10, pricePerUnit: 3000, charges: 0, totalAmount: 30000, occurredAt: DateTime(2026, 1, 10)),
      InvestmentTransactionModel(id: 2, investmentId: 1, accountId: 5, txType: 'buy', quantity: 10, pricePerUnit: 3600, charges: 0, totalAmount: 36000, occurredAt: DateTime(2026, 2, 10)),
      InvestmentTransactionModel(id: 3, investmentId: 2, accountId: 2, txType: 'buy', quantity: 50, pricePerUnit: 110, charges: 0, totalAmount: 5500, occurredAt: DateTime(2026, 2, 15)),
      InvestmentTransactionModel(id: 4, investmentId: 3, accountId: 2, txType: 'buy', quantity: 5, pricePerUnit: 7400, charges: 0, totalAmount: 37000, occurredAt: DateTime(2026, 2, 20)),
    ]);

    trips.add(TripModel(id: 1, userId: 1, name: 'Goa Trip', destination: 'Goa', startDate: DateTime(2026, 5, 1), isGroupTrip: true, budget: 15000, status: 'active'));
    tripMembers.addAll(const [
      TripMemberModel(id: 1, tripId: 1, memberName: 'You', isSelf: true),
      TripMemberModel(id: 2, tripId: 1, memberName: 'Rahul', isSelf: false),
    ]);
    tripAdvances.add(TripAdvanceModel(id: 1, tripId: 1, memberId: 2, accountId: 3, amount: 500, receivedAt: DateTime(2026, 5, 1)));
    tripExpenses.add(TripExpenseModel(id: 1, tripId: 1, paidByMemberId: 1, accountId: 2, description: 'Hotel', amount: 2000, splitType: 'equal', occurredAt: DateTime(2026, 5, 1)));
    tripSplits.addAll(const [
      TripExpenseSplitModel(id: 1, tripExpenseId: 1, memberId: 1, shareAmount: 1000, settledAmount: 0, isSettled: false),
      TripExpenseSplitModel(id: 2, tripExpenseId: 1, memberId: 2, shareAmount: 1000, settledAmount: 0, isSettled: false),
    ]);
  }

  void adjustAccountBalance(int accountId, double delta) {
    final idx = accounts.indexWhere((a) => a.id == accountId);
    if (idx < 0) return;
    final a = accounts[idx];
    accounts[idx] = AccountModel(
      id: a.id,
      userId: a.userId,
      name: a.name,
      type: a.type,
      balance: a.balance + delta,
      isActive: a.isActive,
    );
  }
}
