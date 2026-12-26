class CategoryModel {
  const CategoryModel({
    required this.id,
    required this.userId,
    required this.name,
    required this.kind,
    required this.icon,
    required this.colorHex,
    required this.isDefault,
  });

  final int id;
  final int userId;
  final String name;
  final String kind; // 'income' | 'expense'
  final String icon;
  final String colorHex;
  final bool isDefault;

  factory CategoryModel.fromJson(Map<String, dynamic> json) {
    return CategoryModel(
      id: (json['CategoryID'] as num).toInt(),
      userId: (json['UserID'] as num).toInt(),
      name: json['CategoryName'] as String,
      kind: json['CategoryKind'] as String,
      icon: (json['IconName'] as String?) ?? 'category',
      colorHex: (json['ColorHex'] as String?) ?? '#607D8B',
      isDefault: (json['IsDefault'] as bool?) ?? false,
    );
  }
}
