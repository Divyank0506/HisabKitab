class CreditCardEmiModel {
  const CreditCardEmiModel({
    required this.id,
    required this.userId,
    required this.accountId,
    required this.title,
    this.personName,
    required this.isForFriend,
    required this.principalAmount,
    required this.monthlyAmount,
    required this.interestAndGstPerMonth,
    this.processingFee = 0,
    required this.tenureMonths,
    required this.paidMonths,
    required this.startDate,
    required this.status,
    this.linkedPersonLedgerId,
    this.note,
  });

  final int id;
  final int userId;
  final int accountId;
  final String title;
  final String? personName;
  final bool isForFriend;
  final double principalAmount;
  final double monthlyAmount;
  final double interestAndGstPerMonth;
  final double processingFee;
  final int tenureMonths;
  final int paidMonths;
  final DateTime startDate;
  final String status;
  final int? linkedPersonLedgerId;
  final String? note;

  bool get isActive => status == 'active' && paidMonths < tenureMonths;
  int get remainingMonths => (tenureMonths - paidMonths).clamp(0, tenureMonths);

  /// Approximate remaining principal blocked on the credit card limit.
  double get remainingPrincipalBlocked {
    if (!isActive || tenureMonths <= 0) return 0;
    return (principalAmount * (remainingMonths / tenureMonths))
        .clamp(0, principalAmount);
  }

  double get totalMonthlyOutflow => monthlyAmount + interestAndGstPerMonth;

  /// Next installment amount due (includes one-time processing fee on 1st EMI).
  double get nextInstallmentAmount =>
      paidMonths == 0 ? totalMonthlyOutflow + processingFee : totalMonthlyOutflow;

  factory CreditCardEmiModel.fromJson(Map<String, dynamic> json) {
    return CreditCardEmiModel(
      id: (json['CreditCardEmiID'] as num).toInt(),
      userId: (json['UserID'] as num).toInt(),
      accountId: (json['AccountID'] as num).toInt(),
      title: json['Title'] as String,
      personName: json['PersonName'] as String?,
      isForFriend: (json['IsForFriend'] as bool?) ?? false,
      principalAmount: (json['PrincipalAmount'] as num).toDouble(),
      monthlyAmount: (json['MonthlyAmount'] as num).toDouble(),
      interestAndGstPerMonth:
          (json['InterestAndGstPerMonth'] as num?)?.toDouble() ?? 0,
      processingFee: (json['ProcessingFee'] as num?)?.toDouble() ?? 0,
      tenureMonths: (json['TenureMonths'] as num).toInt(),
      paidMonths: (json['PaidMonths'] as num?)?.toInt() ?? 0,
      startDate: DateTime.parse(json['StartDate'] as String),
      status: (json['Status'] as String?) ?? 'active',
      linkedPersonLedgerId: (json['LinkedPersonLedgerID'] as num?)?.toInt(),
      note: json['Note'] as String?,
    );
  }
}
