import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/features/accounts/data/accounts_repository.dart';
import 'package:money_manager/features/accounts/domain/account_model.dart';
import 'package:money_manager/features/investments/data/investments_repository.dart';
import 'package:money_manager/features/investments/domain/investment_model.dart';
import 'package:money_manager/features/person_ledger/data/person_ledger_repository.dart';
import 'package:money_manager/features/person_ledger/domain/person_ledger_model.dart';
import 'package:money_manager/features/transactions/data/transactions_repository.dart';
import 'package:money_manager/features/transactions/domain/category_model.dart';
import 'package:money_manager/features/transactions/domain/transaction_model.dart';
import 'package:money_manager/features/trips/data/trips_repository.dart';
import 'package:money_manager/features/trips/domain/trip_model.dart';
import 'package:money_manager/main.dart';

void main() {
  testWidgets('Full app screen & data verification across all 5 modules',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final now = DateTime.now();

    const accounts = [
      AccountModel(
        id: 1,
        userId: 1,
        name: 'Cash',
        type: 'cash',
        balance: 10000,
        isActive: true,
      ),
      AccountModel(
        id: 2,
        userId: 1,
        name: 'Bank Account',
        type: 'bank',
        balance: 45000,
        isActive: true,
      ),
      AccountModel(
        id: 3,
        userId: 1,
        name: 'Shop Cashbox',
        type: 'cash',
        balance: 15000,
        isActive: true,
      ),
    ];

    const categories = [
      CategoryModel(
        id: 1,
        userId: 1,
        name: 'Salary',
        kind: 'income',
        icon: 'work',
        colorHex: '#2E7D32',
        isDefault: true,
      ),
      CategoryModel(
        id: 2,
        userId: 1,
        name: 'Shop Income',
        kind: 'income',
        icon: 'storefront',
        colorHex: '#00897B',
        isDefault: true,
      ),
      CategoryModel(
        id: 3,
        userId: 1,
        name: 'Food',
        kind: 'expense',
        icon: 'restaurant',
        colorHex: '#FB8C00',
        isDefault: true,
      ),
    ];

    final transactions = [
      TransactionModel(
        id: 1,
        userId: 1,
        accountId: 2,
        categoryId: 1,
        kind: 'income',
        amount: 50000,
        occurredAt: now,
        note: 'Monthly salary',
      ),
      TransactionModel(
        id: 2,
        userId: 1,
        accountId: 3,
        categoryId: 2,
        kind: 'income',
        amount: 20000,
        occurredAt: now,
        note: 'Shop daily sales',
      ),
      TransactionModel(
        id: 3,
        userId: 1,
        accountId: 1,
        categoryId: 3,
        kind: 'expense',
        amount: 1500,
        occurredAt: now,
        note: 'Dinner',
      ),
    ];

    final ledgers = [
      PersonLedgerModel(
        id: 1,
        userId: 1,
        personName: 'Ramesh',
        direction: 'holding_for_them',
        principalAmount: 5000,
        settledAmount: 0,
        accountId: 1,
        occurredAt: now,
        status: 'open',
        note: 'Sachavva mate',
      ),
      PersonLedgerModel(
        id: 2,
        userId: 1,
        personName: 'Suresh',
        direction: 'lent_to_them',
        principalAmount: 2000,
        settledAmount: 0,
        accountId: 2,
        occurredAt: now,
        status: 'open',
      ),
    ];

    const stock = InvestmentModel(
      id: 1,
      userId: 1,
      assetType: 'stock',
      symbol: 'TCS',
      name: 'Tata Consultancy Services',
      currentPrice: 3600,
    );
    final stockLots = [
      InvestmentTransactionModel(
        id: 1,
        investmentId: 1,
        accountId: 2,
        txType: 'buy',
        quantity: 10,
        pricePerUnit: 3000,
        charges: 0,
        totalAmount: 30000,
        occurredAt: DateTime(2026, 1, 10),
      ),
      InvestmentTransactionModel(
        id: 2,
        investmentId: 1,
        accountId: 2,
        txType: 'buy',
        quantity: 10,
        pricePerUnit: 3600,
        charges: 0,
        totalAmount: 36000,
        occurredAt: DateTime(2026, 2, 10),
      ),
    ];
    final portfolio = [
      InvestmentSummary.compute(investment: stock, transactions: stockLots),
    ];

    final trip = TripModel(
      id: 1,
      userId: 1,
      name: 'Goa Trip',
      destination: 'Goa',
      startDate: DateTime(2026, 5, 1),
      isGroupTrip: true,
      budget: 15000,
      status: 'active',
    );
    const you = TripMemberModel(
      id: 1,
      tripId: 1,
      memberName: 'You',
      isSelf: true,
    );
    const rahul = TripMemberModel(
      id: 2,
      tripId: 1,
      memberName: 'Rahul',
      isSelf: false,
    );
    final tripBundle = TripDetailBundle(
      trip: trip,
      members: const [you, rahul],
      advances: [
        TripAdvanceModel(
          id: 1,
          tripId: 1,
          memberId: 2,
          amount: 500,
          receivedAt: DateTime(2026, 5, 1),
        ),
      ],
      expenses: [
        TripExpenseModel(
          id: 1,
          tripId: 1,
          paidByMemberId: 1,
          description: 'Hotel',
          amount: 2000,
          splitType: 'equal',
          occurredAt: DateTime(2026, 5, 1),
        ),
      ],
      splits: const [
        TripExpenseSplitModel(
          id: 1,
          tripExpenseId: 1,
          memberId: 1,
          shareAmount: 1000,
          settledAmount: 0,
          isSettled: false,
        ),
        TripExpenseSplitModel(
          id: 2,
          tripExpenseId: 1,
          memberId: 2,
          shareAmount: 1000,
          settledAmount: 0,
          isSettled: false,
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accountsProvider.overrideWith((ref) async => accounts),
          categoriesProvider.overrideWith((ref) async => categories),
          transactionsProvider.overrideWith((ref) async => transactions),
          personLedgersProvider.overrideWith((ref) async => ledgers),
          investmentSummariesProvider.overrideWith((ref) async => portfolio),
          tripsProvider.overrideWith((ref) async => [trip]),
          tripDetailProvider(1).overrideWith((ref) async => tripBundle),
        ],
        child: const MoneyManagerApp(),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Verify Dashboard totals
    expect(find.text('Dashboard'), findsWidgets);
    expect(find.text('₹70,000.00'), findsNWidgets(2)); // Cash & Bank + Income
    expect(find.text('₹1,500.00'), findsOneWidget); // Monthly Expense
    expect(find.text('₹72,000.00'), findsOneWidget); // Investments
    expect(find.text('₹5,000.00'), findsOneWidget); // Sachavva Mate
    expect(find.text('₹2,000.00'), findsOneWidget); // Lent

    // 2. Verify Income & Expenses screen + filtering
    await tester.tap(find.text('Income & Expense'));
    await tester.pumpAndSettle();
    expect(find.text('Shop Cashbox'), findsOneWidget);
    expect(find.text('Salary'), findsOneWidget);
    expect(find.text('Shop Income'), findsOneWidget);
    expect(find.text('Food'), findsOneWidget);

    await tester.tap(find.text('Expense'));
    await tester.pumpAndSettle();
    expect(find.text('Food'), findsOneWidget);
    expect(find.text('Salary'), findsNothing);

    // 3. Verify Investments screen + Price History + Weighted Average Price
    await tester.tap(find.text('Investments'));
    await tester.pumpAndSettle();
    expect(find.text('TCS • Tata Consultancy Services'), findsOneWidget);
    expect(find.textContaining('Avg Price: ₹3,300.00'), findsOneWidget);
    await tester.tap(find.text('TCS • Tata Consultancy Services'));
    await tester.pumpAndSettle();
    expect(find.text('Price History (2 lots)'), findsOneWidget);
    expect(find.textContaining('BUY 10 @ ₹3,000.00'), findsOneWidget);
    expect(find.textContaining('BUY 10 @ ₹3,600.00'), findsOneWidget);

    // 4. Verify Sachavva Mate & Lending screen
    await tester.tap(find.text('Sachavva & Lend'));
    await tester.pumpAndSettle();
    expect(find.text('Ramesh'), findsOneWidget);
    await tester.tap(find.text('Lent to Someone'));
    await tester.pumpAndSettle();
    expect(find.text('Suresh'), findsOneWidget);

    // 5. Verify Trips & Group Settlement screen
    await tester.tap(find.text('Trips'));
    await tester.pumpAndSettle();
    expect(find.text('Goa Trip'), findsOneWidget);
    await tester.tap(find.text('Goa Trip'));
    await tester.pumpAndSettle();
    expect(find.text('Total Trip Spent: ₹2,000.00'), findsOneWidget);
    await tester.tap(find.text('Settlement'));
    await tester.pumpAndSettle();
    expect(find.text('Rahul → You'), findsOneWidget);
    expect(find.text('₹500.00'), findsOneWidget);
  });
}
