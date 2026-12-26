import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/features/investments/domain/investment_model.dart';
import 'package:money_manager/features/trips/domain/trip_model.dart';

void main() {
  group('InvestmentSummary.compute', () {
    test('calculates weighted average buy price across multiple lots and partial sell', () {
      const stock = InvestmentModel(
        id: 1,
        userId: 1,
        assetType: 'stock',
        symbol: 'TCS',
        name: 'Tata Consultancy Services',
        currentPrice: 4000,
      );

      final lots = [
        InvestmentTransactionModel(
          id: 1,
          investmentId: 1,
          accountId: 1,
          txType: 'buy',
          quantity: 10,
          pricePerUnit: 3000,
          charges: 0,
          totalAmount: 30000,
          occurredAt: DateTime(2026, 1, 1),
        ),
        InvestmentTransactionModel(
          id: 2,
          investmentId: 1,
          accountId: 1,
          txType: 'buy',
          quantity: 10,
          pricePerUnit: 3600,
          charges: 0,
          totalAmount: 36000,
          occurredAt: DateTime(2026, 2, 1),
        ),
        InvestmentTransactionModel(
          id: 3,
          investmentId: 1,
          accountId: 1,
          txType: 'sell',
          quantity: 5,
          pricePerUnit: 3800,
          charges: 0,
          totalAmount: 19000,
          occurredAt: DateTime(2026, 3, 1),
        ),
      ];

      final summary = InvestmentSummary.compute(
        investment: stock,
        transactions: lots,
      );

      expect(summary.heldQuantity, 15);
      expect(summary.averageBuyPrice, closeTo(3300, 0.01));
      expect(summary.realizedPnl, closeTo(2500, 0.01));
      expect(summary.currentValue, closeTo(60000, 0.01));
      expect(summary.unrealizedPnl, closeTo(10500, 0.01));
    });
  });

  group('TripDetailBundle.computeSettlements', () {
    test('computes net settlements including advances and splits', () {
      final trip = TripModel(
        id: 1,
        userId: 1,
        name: 'Goa Trip',
        startDate: DateTime(2026, 5, 1),
        isGroupTrip: true,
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

      final bundle = TripDetailBundle(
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

      final transfers = bundle.computeSettlements();
      expect(transfers.length, 1);
      expect(transfers.first.fromMember.id, 2);
      expect(transfers.first.toMember.id, 1);
      expect(transfers.first.amount, closeTo(500, 0.01));
    });
  });
}
