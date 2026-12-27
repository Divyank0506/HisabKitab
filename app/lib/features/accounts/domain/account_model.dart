class AccountModel {
  const AccountModel({
    required this.id,
    required this.userId,
    required this.name,
    required this.type,
    required this.balance,
    required this.isActive,
    this.creditLimit,
    this.billingDay,
    this.dueDay,
  });

  final int id;
  final int userId;
  final String name;
  final String type;
  final double balance;
  final bool isActive;
  final double? creditLimit;
  final int? billingDay;
  final int? dueDay;

  bool get isCreditCard => type == 'credit_card';

  factory AccountModel.fromJson(Map<String, dynamic> json) {
    return AccountModel(
      id: (json['AccountID'] as num).toInt(),
      userId: (json['UserID'] as num).toInt(),
      name: json['AccountName'] as String,
      type: json['AccountType'] as String,
      balance: (json['Balance'] as num).toDouble(),
      isActive: (json['IsActive'] as bool?) ?? true,
      creditLimit: (json['CreditLimit'] as num?)?.toDouble(),
      billingDay: (json['BillingDay'] as num?)?.toInt(),
      dueDay: (json['DueDay'] as num?)?.toInt(),
    );
  }
}
