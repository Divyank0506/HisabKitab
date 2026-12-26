class TripModel {
  const TripModel({
    required this.id,
    required this.userId,
    required this.name,
    this.destination,
    required this.startDate,
    this.endDate,
    required this.isGroupTrip,
    this.budget,
    required this.status,
    this.note,
  });

  final int id;
  final int userId;
  final String name;
  final String? destination;
  final DateTime startDate;
  final DateTime? endDate;
  final bool isGroupTrip;
  final double? budget;
  final String status;
  final String? note;

  factory TripModel.fromJson(Map<String, dynamic> json) {
    return TripModel(
      id: (json['TripID'] as num).toInt(),
      userId: (json['UserID'] as num).toInt(),
      name: json['TripName'] as String,
      destination: json['Destination'] as String?,
      startDate: DateTime.parse(json['StartDate'] as String),
      endDate: json['EndDate'] != null
          ? DateTime.parse(json['EndDate'] as String)
          : null,
      isGroupTrip: (json['IsGroupTrip'] as bool?) ?? false,
      budget: (json['Budget'] as num?)?.toDouble(),
      status: (json['Status'] as String?) ?? 'active',
      note: json['Note'] as String?,
    );
  }
}

class TripMemberModel {
  const TripMemberModel({
    required this.id,
    required this.tripId,
    required this.memberName,
    required this.isSelf,
  });

  final int id;
  final int tripId;
  final String memberName;
  final bool isSelf;

  factory TripMemberModel.fromJson(Map<String, dynamic> json) {
    return TripMemberModel(
      id: (json['TripMemberID'] as num).toInt(),
      tripId: (json['TripID'] as num).toInt(),
      memberName: json['MemberName'] as String,
      isSelf: (json['IsSelf'] as bool?) ?? false,
    );
  }
}

class TripAdvanceModel {
  const TripAdvanceModel({
    required this.id,
    required this.tripId,
    required this.memberId,
    this.accountId,
    required this.amount,
    required this.receivedAt,
    this.note,
  });

  final int id;
  final int tripId;
  final int memberId;
  final int? accountId;
  final double amount;
  final DateTime receivedAt;
  final String? note;

  factory TripAdvanceModel.fromJson(Map<String, dynamic> json) {
    return TripAdvanceModel(
      id: (json['TripAdvanceID'] as num).toInt(),
      tripId: (json['TripID'] as num).toInt(),
      memberId: (json['TripMemberID'] as num).toInt(),
      accountId: (json['AccountID'] as num?)?.toInt(),
      amount: (json['Amount'] as num).toDouble(),
      receivedAt: DateTime.parse(json['ReceivedAt'] as String).toLocal(),
      note: json['Note'] as String?,
    );
  }
}

class TripExpenseModel {
  const TripExpenseModel({
    required this.id,
    required this.tripId,
    required this.paidByMemberId,
    this.accountId,
    this.categoryId,
    required this.description,
    required this.amount,
    required this.splitType,
    required this.occurredAt,
  });

  final int id;
  final int tripId;
  final int paidByMemberId;
  final int? accountId;
  final int? categoryId;
  final String description;
  final double amount;
  final String splitType;
  final DateTime occurredAt;

  factory TripExpenseModel.fromJson(Map<String, dynamic> json) {
    return TripExpenseModel(
      id: (json['TripExpenseID'] as num).toInt(),
      tripId: (json['TripID'] as num).toInt(),
      paidByMemberId: (json['PaidByTripMemberID'] as num).toInt(),
      accountId: (json['AccountID'] as num?)?.toInt(),
      categoryId: (json['CategoryID'] as num?)?.toInt(),
      description: json['Description'] as String,
      amount: (json['Amount'] as num).toDouble(),
      splitType: (json['SplitType'] as String?) ?? 'equal',
      occurredAt: DateTime.parse(json['OccurredAt'] as String).toLocal(),
    );
  }
}

class TripExpenseSplitModel {
  const TripExpenseSplitModel({
    required this.id,
    required this.tripExpenseId,
    required this.memberId,
    required this.shareAmount,
    required this.settledAmount,
    required this.isSettled,
  });

  final int id;
  final int tripExpenseId;
  final int memberId;
  final double shareAmount;
  final double settledAmount;
  final bool isSettled;

  factory TripExpenseSplitModel.fromJson(Map<String, dynamic> json) {
    return TripExpenseSplitModel(
      id: (json['TripExpenseSplitID'] as num).toInt(),
      tripExpenseId: (json['TripExpenseID'] as num).toInt(),
      memberId: (json['TripMemberID'] as num).toInt(),
      shareAmount: (json['ShareAmount'] as num).toDouble(),
      settledAmount: (json['SettledAmount'] as num?)?.toDouble() ?? 0,
      isSettled: (json['IsSettled'] as bool?) ?? false,
    );
  }
}

class SettlementTransfer {
  const SettlementTransfer({
    required this.fromMember,
    required this.toMember,
    required this.amount,
  });

  final TripMemberModel fromMember;
  final TripMemberModel toMember;
  final double amount;
}

class TripDetailBundle {
  const TripDetailBundle({
    required this.trip,
    required this.members,
    required this.advances,
    required this.expenses,
    required this.splits,
  });

  final TripModel trip;
  final List<TripMemberModel> members;
  final List<TripAdvanceModel> advances;
  final List<TripExpenseModel> expenses;
  final List<TripExpenseSplitModel> splits;

  double get totalSpent =>
      expenses.fold<double>(0, (sum, e) => sum + e.amount);

  Map<int, double> computeNetBalances() {
    final balances = <int, double>{
      for (final m in members) m.id: 0,
    };

    for (final adv in advances) {
      balances[adv.memberId] = (balances[adv.memberId] ?? 0) + adv.amount;
    }
    for (final exp in expenses) {
      balances[exp.paidByMemberId] =
          (balances[exp.paidByMemberId] ?? 0) + exp.amount;
    }
    for (final split in splits) {
      balances[split.memberId] =
          (balances[split.memberId] ?? 0) - split.shareAmount;
    }

    return balances;
  }

  List<SettlementTransfer> computeSettlements() {
    final balances = computeNetBalances();
    final memberMap = {for (final m in members) m.id: m};

    final debtors = <MapEntry<int, double>>[];
    final creditors = <MapEntry<int, double>>[];

    for (final entry in balances.entries) {
      if (entry.value < -0.01) {
        debtors.add(MapEntry(entry.key, -entry.value));
      } else if (entry.value > 0.01) {
        creditors.add(MapEntry(entry.key, entry.value));
      }
    }

    debtors.sort((a, b) => b.value.compareTo(a.value));
    creditors.sort((a, b) => b.value.compareTo(a.value));

    final transfers = <SettlementTransfer>[];
    var i = 0;
    var j = 0;

    while (i < debtors.length && j < creditors.length) {
      final debtor = debtors[i];
      final creditor = creditors[j];
      final amount =
          debtor.value < creditor.value ? debtor.value : creditor.value;

      final fromM = memberMap[debtor.key];
      final toM = memberMap[creditor.key];
      if (fromM != null && toM != null && amount > 0.01) {
        transfers.add(
          SettlementTransfer(
            fromMember: fromM,
            toMember: toM,
            amount: amount,
          ),
        );
      }

      final remDebtor = debtor.value - amount;
      final remCreditor = creditor.value - amount;
      debtors[i] = MapEntry(debtor.key, remDebtor);
      creditors[j] = MapEntry(creditor.key, remCreditor);

      if (remDebtor <= 0.01) i++;
      if (remCreditor <= 0.01) j++;
    }

    return transfers;
  }
}
