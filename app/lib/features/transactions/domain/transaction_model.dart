class TransactionModel {
  const TransactionModel({
    required this.id,
    required this.userId,
    required this.accountId,
    this.transferToAccountId,
    this.categoryId,
    this.tripId,
    required this.kind,
    required this.amount,
    required this.occurredAt,
    this.note,
  });

  final int id;
  final int userId;
  final int accountId;
  final int? transferToAccountId;
  final int? categoryId;
  final int? tripId;
  final String kind; // 'income' | 'expense' | 'transfer'
  final double amount;
  final DateTime occurredAt;
  final String? note;

  factory TransactionModel.fromJson(Map<String, dynamic> json) {
    return TransactionModel(
      id: (json['TransactionID'] as num).toInt(),
      userId: (json['UserID'] as num).toInt(),
      accountId: (json['AccountID'] as num).toInt(),
      transferToAccountId: (json['TransferToAccountID'] as num?)?.toInt(),
      categoryId: (json['CategoryID'] as num?)?.toInt(),
      tripId: (json['TripID'] as num?)?.toInt(),
      kind: json['TransactionKind'] as String,
      amount: (json['Amount'] as num).toDouble(),
      occurredAt: DateTime.parse(json['OccurredAt'] as String).toLocal(),
      note: json['Note'] as String?,
    );
  }
}
