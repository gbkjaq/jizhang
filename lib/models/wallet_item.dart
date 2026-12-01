class WalletItem {
  final String id;
  final String name;
  final bool includeInTotal;
  final String createdAt;
  final String updatedAt;

  const WalletItem({
    required this.id,
    required this.name,
    this.includeInTotal = true,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'include_in_total': includeInTotal ? 1 : 0,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  factory WalletItem.fromMap(Map<String, dynamic> map) {
    return WalletItem(
      id: map['id'] as String,
      name: map['name'] as String,
      includeInTotal: (map['include_in_total'] as int?) != 0,
      createdAt: map['created_at'] as String,
      updatedAt: map['updated_at'] as String,
    );
  }

  WalletItem copyWith({
    String? id,
    String? name,
    bool? includeInTotal,
    String? createdAt,
    String? updatedAt,
  }) {
    return WalletItem(
      id: id ?? this.id,
      name: name ?? this.name,
      includeInTotal: includeInTotal ?? this.includeInTotal,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// 单个钱包的月度收支统计。
class WalletMonthlySummary {
  final double income;
  final double expense;

  const WalletMonthlySummary({this.income = 0, this.expense = 0});

  /// 结余：支出为负数时直接相加，否则从收入中扣除支出。
  double get balance => expense < 0 ? income + expense : income - expense;
}
