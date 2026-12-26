import 'dart:math' as math;

class InvestmentModel {
  const InvestmentModel({
    required this.id,
    required this.userId,
    required this.assetType,
    this.symbol,
    required this.name,
    this.exchange,
    required this.currentPrice,
    this.sipDayOfMonth,
    this.note,
  });

  final int id;
  final int userId;
  /// 'stock' | 'sip' | 'gold' | 'other'
  final String assetType;
  final String? symbol;
  final String name;
  final String? exchange;
  final double currentPrice;
  final int? sipDayOfMonth;
  final String? note;

  factory InvestmentModel.fromJson(Map<String, dynamic> json) {
    return InvestmentModel(
      id: (json['InvestmentID'] as num).toInt(),
      userId: (json['UserID'] as num).toInt(),
      assetType: json['AssetType'] as String,
      symbol: json['Symbol'] as String?,
      name: json['AssetName'] as String,
      exchange: json['Exchange'] as String?,
      currentPrice: (json['CurrentPrice'] as num).toDouble(),
      sipDayOfMonth: (json['SipDayOfMonth'] as num?)?.toInt(),
      note: json['Note'] as String?,
    );
  }
}

class InvestmentTransactionModel {
  const InvestmentTransactionModel({
    required this.id,
    required this.investmentId,
    required this.accountId,
    required this.txType,
    required this.quantity,
    required this.pricePerUnit,
    required this.charges,
    required this.totalAmount,
    required this.occurredAt,
    this.note,
  });

  final int id;
  final int investmentId;
  final int accountId;
  /// 'buy' | 'sell' | 'dividend'
  final String txType;
  final double quantity;
  final double pricePerUnit;
  final double charges;
  final double totalAmount;
  final DateTime occurredAt;
  final String? note;

  factory InvestmentTransactionModel.fromJson(Map<String, dynamic> json) {
    return InvestmentTransactionModel(
      id: (json['InvestmentTransactionID'] as num).toInt(),
      investmentId: (json['InvestmentID'] as num).toInt(),
      accountId: (json['AccountID'] as num).toInt(),
      txType: json['TxType'] as String,
      quantity: (json['Quantity'] as num).toDouble(),
      pricePerUnit: (json['PricePerUnit'] as num).toDouble(),
      charges: (json['Charges'] as num).toDouble(),
      totalAmount: (json['TotalAmount'] as num).toDouble(),
      occurredAt: DateTime.parse(json['OccurredAt'] as String).toLocal(),
      note: json['Note'] as String?,
    );
  }
}

class InvestmentSummary {
  const InvestmentSummary({
    required this.investment,
    required this.lots,
    required this.heldQuantity,
    required this.averageBuyPrice,
    required this.investedCostBasis,
    required this.currentValue,
    required this.unrealizedPnl,
    required this.realizedPnl,
  });

  final InvestmentModel investment;
  final List<InvestmentTransactionModel> lots;
  final double heldQuantity;
  final double averageBuyPrice;
  final double investedCostBasis;
  final double currentValue;
  final double unrealizedPnl;
  final double realizedPnl;

  factory InvestmentSummary.compute({
    required InvestmentModel investment,
    required List<InvestmentTransactionModel> transactions,
  }) {
    final chronological = [...transactions]
      ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));

    double heldQty = 0;
    double costBasis = 0;
    double realizedPnl = 0;

    for (final tx in chronological) {
      if (tx.txType == 'buy') {
        heldQty += tx.quantity;
        costBasis += (tx.quantity * tx.pricePerUnit) + tx.charges;
      } else if (tx.txType == 'sell' && heldQty > 0) {
        final avgCost = costBasis / heldQty;
        final soldQty = math.min(tx.quantity, heldQty);
        final proceeds = (soldQty * tx.pricePerUnit) - tx.charges;
        realizedPnl += proceeds - (soldQty * avgCost);
        costBasis -= soldQty * avgCost;
        heldQty -= soldQty;
      } else if (tx.txType == 'dividend') {
        realizedPnl += tx.totalAmount;
      }
    }

    final avgPrice = heldQty > 0 ? costBasis / heldQty : 0.0;
    final effectivePrice =
        investment.currentPrice > 0 ? investment.currentPrice : avgPrice;
    final currentVal = heldQty * effectivePrice;

    return InvestmentSummary(
      investment: investment,
      lots: [...transactions]..sort((a, b) => b.occurredAt.compareTo(a.occurredAt)),
      heldQuantity: heldQty,
      averageBuyPrice: avgPrice,
      investedCostBasis: costBasis,
      currentValue: currentVal,
      unrealizedPnl: currentVal - costBasis,
      realizedPnl: realizedPnl,
    );
  }
}
