import '../models/bill_item.dart';
import 'format.dart';

class ChartYBounds {
  final double minY;
  final double maxY;
  final bool hasData;

  const ChartYBounds({
    required this.minY,
    required this.maxY,
    required this.hasData,
  });
}

/// 图表 Y 轴范围。收支模式固定从 0 开始，结余模式允许负值。
ChartYBounds chartYBounds(Iterable<double> values, {bool allowNegative = false}) {
  var min = 0.0;
  var max = 0.0;
  var hasData = false;
  for (final value in values) {
    if (value > max) max = value;
    if (value < min) min = value;
    if (value != 0) hasData = true;
  }
  if (!hasData) {
    return const ChartYBounds(minY: 0, maxY: 100, hasData: false);
  }
  return ChartYBounds(
    minY: allowNegative && min < 0 ? min * 1.15 : 0,
    maxY: max > 0 ? max * 1.15 : 100,
    hasData: true,
  );
}

/// 带正负号的金额文本，用于结余模式账单列表。
String signedAmountText(double value) =>
    '${value < 0 ? '-' : '+'}${formatAmount(value.abs())}';

/// 结余是周期净额，没有分类占比，因此不展示分类排行榜。
bool shouldShowRanking(String chartType) => chartType != 'balance';

/// 折线点对应周期的账单：收支模式取金额最高的前三条，结余模式返回全部。
List<BillItem> billsForChartSpot({
  required List<BillItem> bills,
  required String datePrefix,
  bool limitToTop3 = true,
}) {
  final matched = bills.where((b) => b.date.startsWith(datePrefix)).toList()
    ..sort((a, b) => b.amount.compareTo(a.amount));
  return limitToTop3 ? matched.take(3).toList() : matched;
}
