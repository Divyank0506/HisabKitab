class AccountModel {
  const AccountModel({
    required this.id,
    required this.userId,
    required this.name,
    required this.type,
    required this.balance,
    required this.isActive,
  });

  final int id;
  final int userId;
  final String name;
  final String type;
  final double balance;
  final bool isActive;

  factory AccountModel.fromJson(Map<String, dynamic> json) {
    return AccountModel(
      id: (json['AccountID'] as num).toInt(),
      userId: (json['UserID'] as num).toInt(),
      name: json['AccountName'] as String,
      type: json['AccountType'] as String,
      balance: (json['Balance'] as num).toDouble(),
      isActive: (json['IsActive'] as bool?) ?? true,
    );
  }
}
