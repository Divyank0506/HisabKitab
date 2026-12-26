class PersonLedgerModel {
  const PersonLedgerModel({
    required this.id,
    required this.userId,
    required this.personName,
    this.phone,
    required this.direction,
    required this.principalAmount,
    required this.settledAmount,
    required this.accountId,
    required this.occurredAt,
    this.dueDate,
    required this.status,
    this.note,
  });

  final int id;
  final int userId;
  final String personName;
  final String? phone;
  /// 'holding_for_them' (Sachavva mate) or 'lent_to_them'
  final String direction;
  final double principalAmount;
  final double settledAmount;
  final int accountId;
  final DateTime occurredAt;
  final DateTime? dueDate;
  /// 'open' | 'partial' | 'settled'
  final String status;
  final String? note;

  double get remainingAmount =>
      (principalAmount - settledAmount).clamp(0, principalAmount);

  bool get isHoldingForThem => direction == 'holding_for_them';

  factory PersonLedgerModel.fromJson(Map<String, dynamic> json) {
    return PersonLedgerModel(
      id: (json['PersonLedgerID'] as num).toInt(),
      userId: (json['UserID'] as num).toInt(),
      personName: json['PersonName'] as String,
      phone: json['PhoneNumber'] as String?,
      direction: json['Direction'] as String,
      principalAmount: (json['PrincipalAmount'] as num).toDouble(),
      settledAmount: (json['SettledAmount'] as num).toDouble(),
      accountId: (json['AccountID'] as num).toInt(),
      occurredAt: DateTime.parse(json['OccurredAt'] as String).toLocal(),
      dueDate: json['DueDate'] != null
          ? DateTime.parse(json['DueDate'] as String)
          : null,
      status: json['Status'] as String,
      note: json['Note'] as String?,
    );
  }
}

class PersonLedgerPaymentModel {
  const PersonLedgerPaymentModel({
    required this.id,
    required this.ledgerId,
    required this.accountId,
    required this.amount,
    required this.paidAt,
    this.note,
    this.entryKind = 'settlement',
  });

  final int id;
  final int ledgerId;
  final int accountId;
  final double amount;
  final DateTime paidAt;
  final String? note;
  /// 'settlement' (return/receive) or 'topup' (taken/given again)
  final String entryKind;

  bool get isTopUp => entryKind == 'topup';

  factory PersonLedgerPaymentModel.fromJson(Map<String, dynamic> json) {
    return PersonLedgerPaymentModel(
      id: (json['PersonLedgerPaymentID'] as num).toInt(),
      ledgerId: (json['PersonLedgerID'] as num).toInt(),
      accountId: (json['AccountID'] as num).toInt(),
      amount: (json['Amount'] as num).toDouble(),
      paidAt: DateTime.parse(json['PaidAt'] as String).toLocal(),
      note: json['Note'] as String?,
      entryKind: (json['EntryKind'] as String?) ?? 'settlement',
    );
  }
}
