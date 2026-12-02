import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/account_data.dart';
import '../db/database_helper.dart';
import '../models/bill_item.dart';
import '../providers/chart_provider.dart';
import '../providers/navigation_provider.dart';
import '../providers/payment_method_provider.dart';
import '../providers/wallet_provider.dart';
import '../theme/app_theme.dart';
import '../utils/chart_stats.dart';
import '../utils/icon_helper.dart';
import '../widgets/chart_type_selector.dart';
import '../widgets/payment_method_widgets.dart';

class ChartPage extends ConsumerStatefulWidget {
  const ChartPage({super.key});
  @override
  ConsumerState<ChartPage> createState() => _ChartPageState();
}

class _ChartPageState extends ConsumerState<ChartPage> {
  List<BillItem> _bills = [];
  Map<String, double> _prevPeriodByCategory = {};
  String _selectedPaymentMethod = '';
  final Map<ChartPeriod, String?> _expandedCategoryByPeriod = {
    ChartPeriod.week: null,
    ChartPeriod.month: null,
    ChartPeriod.year: null,
  };
  bool _loading = true;

  /// 计算让 idx 居中的 scroll offset，clamp 到实际 maxScrollExtent
  double _calcPickerOffset(
    int idx,
    int itemCount,
    double itemW,
    double screenW,
  ) {
    final maxScroll = (itemCount * itemW - screenW).clamp(0.0, double.infinity);
    return (idx * itemW - screenW / 2 + itemW / 2).clamp(0.0, maxScroll);
  }

  ScrollController _weekScrollCtrl = ScrollController();
  ScrollController _monthScrollCtrl = ScrollController();
  ScrollController _yearScrollCtrl = ScrollController();
  bool _pickerScrolling = false;
  int _loadRequestSeq = 0;

  @override
  void initState() {
    super.initState();
    // 初始化各controller的initialScrollOffset，让第一帧就在正确位置
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initScrollControllers();
      Future.microtask(_loadData);
    });
  }

  /// 重置所有时间选择器到当前日期
  void _resetToNow() {
    ref.invalidate(selectedWeekProvider);
    ref.invalidate(selectedChartMonthProvider);
    ref.invalidate(selectedYearProvider);
    _selectedPaymentMethod = '';
    _initScrollControllers();
    _loadData();
  }

  void _initScrollControllers() {
    final screenW = MediaQuery.of(context).size.width;
    final double itemW = screenW / 5;

    // 周
    final currentWeekLabel = weekInfoOf(DateTime.now()).label;
    final weeks = generateWeekList();
    final wIdx = weeks.indexWhere((w) => w.label == currentWeekLabel);
    debugPrint(
      '[ChartInit] week: label=$currentWeekLabel idx=$wIdx total=${weeks.length}',
    );
    if (wIdx >= 0) {
      final offset = _calcPickerOffset(wIdx, weeks.length, itemW, screenW);
      _weekScrollCtrl.dispose();
      _weekScrollCtrl = ScrollController(initialScrollOffset: offset);
    }

    // 月
    final now = DateTime.now();
    final currentMonth = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    final months = generateMonthList();
    final mIdx = months.indexOf(currentMonth);
    if (mIdx >= 0) {
      final offset = _calcPickerOffset(mIdx, months.length, itemW, screenW);
      _monthScrollCtrl.dispose();
      _monthScrollCtrl = ScrollController(initialScrollOffset: offset);
    }

    // 年
    final currentYear = '${now.year}';
    final years = generateYearList();
    final yIdx = years.indexOf(currentYear);
    if (yIdx >= 0) {
      final offset = _calcPickerOffset(yIdx, years.length, itemW, screenW);
      _yearScrollCtrl.dispose();
      _yearScrollCtrl = ScrollController(initialScrollOffset: offset);
    }
    setState(() {});
  }

  @override
  void dispose() {
    _weekScrollCtrl.dispose();
    _monthScrollCtrl.dispose();
    _yearScrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final requestSeq = ++_loadRequestSeq;
    if (mounted) setState(() => _loading = true);
    final period = ref.read(chartPeriodProvider);
    final type = ref.read(chartTypeProvider);
    final db = DatabaseHelper.instance;
    List<BillItem> bills = [];
    List<BillItem> prevBills = [];
    final walletIds = await ref.read(effectiveStatsWalletIdsProvider.future);
    switch (period) {
      case ChartPeriod.week:
        final w = ref.read(selectedWeekProvider);
        final start =
            '${w.startDate.year}-${w.startDate.month.toString().padLeft(2, '0')}-${w.startDate.day.toString().padLeft(2, '0')}';
        final end =
            '${w.endDate.year}-${w.endDate.month.toString().padLeft(2, '0')}-${w.endDate.day.toString().padLeft(2, '0')}';
        bills = await db.getBillsByDateRange(
          start,
          end,
          paymentMethod: _selectedPaymentMethod.isEmpty
              ? null
              : _selectedPaymentMethod,
          walletIds: walletIds,
        );
        // 上一周
        final prevStart = w.startDate.subtract(const Duration(days: 7));
        final prevEnd = w.endDate.subtract(const Duration(days: 7));
        final ps =
            '${prevStart.year}-${prevStart.month.toString().padLeft(2, '0')}-${prevStart.day.toString().padLeft(2, '0')}';
        final pe =
            '${prevEnd.year}-${prevEnd.month.toString().padLeft(2, '0')}-${prevEnd.day.toString().padLeft(2, '0')}';
        prevBills = await db.getBillsByDateRange(
          ps,
          pe,
          paymentMethod: _selectedPaymentMethod.isEmpty
              ? null
              : _selectedPaymentMethod,
          walletIds: walletIds,
        );
      case ChartPeriod.month:
        final m = ref.read(selectedChartMonthProvider);
        bills = await db.getBillsByMonth(
          m,
          paymentMethod: _selectedPaymentMethod.isEmpty
              ? null
              : _selectedPaymentMethod,
          walletIds: walletIds,
        );
        // 上一月
        final parts = m.split('-');
        final dt = DateTime(int.parse(parts[0]), int.parse(parts[1]) - 1, 1);
        final prevM = '${dt.year}-${dt.month.toString().padLeft(2, '0')}';
        prevBills = await db.getBillsByMonth(
          prevM,
          paymentMethod: _selectedPaymentMethod.isEmpty
              ? null
              : _selectedPaymentMethod,
          walletIds: walletIds,
        );
      case ChartPeriod.year:
        final y = ref.read(selectedYearProvider);
        bills = await db.getBillsByYear(
          y,
          paymentMethod: _selectedPaymentMethod.isEmpty
              ? null
              : _selectedPaymentMethod,
          walletIds: walletIds,
        );
        // 上一年
        final prevY = '${int.parse(y) - 1}';
        prevBills = await db.getBillsByYear(
          prevY,
          paymentMethod: _selectedPaymentMethod.isEmpty
              ? null
              : _selectedPaymentMethod,
          walletIds: walletIds,
        );
    }
    // 按分类汇总上一周期数据
    final prevMap = <String, double>{};
    for (final b in prevBills.where((b) => b.type == type)) {
      prevMap[b.category] = (prevMap[b.category] ?? 0) + b.amount;
    }
    if (mounted && requestSeq == _loadRequestSeq) {
      setState(() {
        _bills = bills;
        _prevPeriodByCategory = prevMap;
        final availableCategories = bills
            .where((bill) => bill.type == type)
            .map((bill) => bill.category)
            .toSet();
        final expandedCategory = _expandedCategoryByPeriod[period];
        if (expandedCategory != null &&
            !availableCategories.contains(expandedCategory)) {
          _expandedCategoryByPeriod[period] = null;
        }
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(paymentMethodsProvider);
    ref.listen(paymentMethodsProvider, (_, next) {
      final ids = (next.value ?? const []).map((e) => e.id).toSet();
      if (_selectedPaymentMethod.isNotEmpty && !ids.contains(_selectedPaymentMethod)) {
        setState(() {
          _selectedPaymentMethod = '';
          _loading = true;
        });
        _loadData();
      }
    });
    ref.listen(effectiveStatsWalletIdsProvider, (_, __) => _loadData());
    // 图表统计范围不变，但点击后的账单明细只展示当前钱包。
    ref.listen(currentWalletIdProvider, (_, _) => _loadData());
    // 切入图表页时重置到当前日期
    ref.listen(navigationProvider, (prev, next) {
      if (next == 1 && prev != 1) _resetToNow();
    });
    ref.listen(chartPeriodProvider, (_, _) => _loadData());
    ref.listen(selectedWeekProvider, (_, _) => _loadData());
    ref.listen(selectedChartMonthProvider, (_, _) => _loadData());
    ref.listen(selectedYearProvider, (_, _) => _loadData());
    ref.listen(chartTypeProvider, (_, _) => setState(() {}));

    final type = ref.watch(chartTypeProvider);
    final period = ref.watch(chartPeriodProvider);
    final isBalance = type == 'balance';
    final filtered = isBalance
        ? List<BillItem>.from(_bills)
        : _bills.where((b) => b.type == type).toList();
    final total = filtered.fold<double>(
      0,
      (s, b) => s + (isBalance ? b.netAmount : b.amount),
    );

    // 用于动画切换的唯一key
    String periodKey;
    switch (period) {
      case ChartPeriod.week:
        periodKey = 'w_${ref.watch(selectedWeekProvider).label}';
      case ChartPeriod.month:
        periodKey = 'm_${ref.watch(selectedChartMonthProvider)}';
      case ChartPeriod.year:
        periodKey = 'y_${ref.watch(selectedYearProvider)}';
    }

    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(
        children: [
          _buildHeader(type),
          _buildPeriodTabs(period),
          _buildPeriodSelector(period),
          _buildPaymentMethodFilter(),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    switchInCurve: Curves.easeOut,
                    switchOutCurve: Curves.easeIn,
                    child: ListView(
                      key: ValueKey(periodKey + type),
                      padding: EdgeInsets.zero,
                      children: [
                        _buildSummaryAndChart(total, filtered, period),
                        if (shouldShowRanking(type))
                          _buildRankingList(filtered, total, type, period),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentMethodFilter() {
    return Container(
      color: AppColors.primary.withValues(alpha: 0.18),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        children: [
          const Text(
            '支付方式',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: PaymentMethodFilterStrip(
              selectedMethod: _selectedPaymentMethod,
              onChanged: (value) {
                setState(() {
                  _selectedPaymentMethod = value;
                  _expandedCategoryByPeriod[ref.read(chartPeriodProvider)] = null;
                  _loading = true;
                });
                _loadData();
              },
            ),
          ),
        ],
      ),
    );
  }

  // ==================== 顶部标题 ====================
  Widget _buildHeader(String type) {
    return Container(
      color: AppColors.primary,
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + 12,
        bottom: 10,
      ),
      child: Center(
        child: ChartTypeSelector(
          value: type,
          onChanged: (value) => ref.read(chartTypeProvider.notifier).set(value),
        ),
      ),
    );
  }

  // ==================== 周/月/年 Tab ====================
  Widget _buildPeriodTabs(ChartPeriod period) {
    const labels = {
      ChartPeriod.week: '周',
      ChartPeriod.month: '月',
      ChartPeriod.year: '年',
    };
    var tabRadius = BorderRadius.zero;
    if (period == ChartPeriod.week) {
      tabRadius = BorderRadius.only(
        topLeft: Radius.circular(4),
        bottomLeft: Radius.circular(4),
      );
    } else if (period == ChartPeriod.year) {
      tabRadius = BorderRadius.only(
        topRight: Radius.circular(4),
        bottomRight: Radius.circular(4),
      );
    }

    return Container(
      color: AppColors.primary,
      padding: const EdgeInsets.fromLTRB(24, 6, 24, 12),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: Colors.black87),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: ChartPeriod.values.map((p) {
            final sel = p == period;
            return Expanded(
              child: GestureDetector(
                onTap: () {
                  if (p == period) return;
                  setState(() {
                    _expandedCategoryByPeriod[period] = null;
                  });
                  // 重建controller，让选中日期居中显示
                  final screenW = MediaQuery.of(context).size.width;
                  final double itemW = screenW / 5;
                  switch (p) {
                    case ChartPeriod.week:
                      final weeks = generateWeekList();
                      final cur = ref.read(selectedWeekProvider).label;
                      final idx = weeks.indexWhere((w) => w.label == cur);
                      final offset = idx >= 0
                          ? _calcPickerOffset(idx, weeks.length, itemW, screenW)
                          : 0.0;
                      _weekScrollCtrl.dispose();
                      _weekScrollCtrl = ScrollController(
                        initialScrollOffset: offset,
                      );
                    case ChartPeriod.month:
                      final months = generateMonthList();
                      final cur = ref.read(selectedChartMonthProvider);
                      final idx = months.indexOf(cur);
                      final offset = idx >= 0
                          ? _calcPickerOffset(
                              idx,
                              months.length,
                              itemW,
                              screenW,
                            )
                          : 0.0;
                      _monthScrollCtrl.dispose();
                      _monthScrollCtrl = ScrollController(
                        initialScrollOffset: offset,
                      );
                    case ChartPeriod.year:
                      final years = generateYearList();
                      final cur = ref.read(selectedYearProvider);
                      final idx = years.indexOf(cur);
                      final offset = idx >= 0
                          ? _calcPickerOffset(idx, years.length, itemW, screenW)
                          : 0.0;
                      _yearScrollCtrl.dispose();
                      _yearScrollCtrl = ScrollController(
                        initialScrollOffset: offset,
                      );
                  }
                  ref.read(chartPeriodProvider.notifier).set(p);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  decoration: BoxDecoration(
                    color: sel ? Colors.black87 : Colors.transparent,
                    borderRadius: tabRadius,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    labels[p]!,
                    style: TextStyle(
                      color: sel ? Colors.white : Colors.black87,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  // ==================== 横向时间选择器 ====================
  Widget _buildPeriodSelector(ChartPeriod period) {
    final now = DateTime.now();
    switch (period) {
      case ChartPeriod.week:
        final weeks = generateWeekList();
        final cur = ref.watch(selectedWeekProvider).label;
        final thisWeekLabel = weekInfoOf(now).label;
        final lastWeekLabel = weekInfoOf(
          now.subtract(const Duration(days: 7)),
        ).label;
        return _horizontalPicker(
          controller: _weekScrollCtrl,
          items: weeks.map((w) => w.label).toList(),
          selected: cur,
          displayOverrides: {thisWeekLabel: '本周', lastWeekLabel: '上周'},
          onTap: (label) {
            final w = weeks.firstWhere((w) => w.label == label);
            ref.read(selectedWeekProvider.notifier).set(w);
          },
        );
      case ChartPeriod.month:
        final months = generateMonthList();
        final cur = ref.watch(selectedChartMonthProvider);
        final thisMonth = '${now.year}-${now.month.toString().padLeft(2, '0')}';
        final prevDt = DateTime(now.year, now.month - 1, 1);
        final lastMonth =
            '${prevDt.year}-${prevDt.month.toString().padLeft(2, '0')}';
        return _horizontalPicker(
          controller: _monthScrollCtrl,
          items: months.map((m) => '$m月').toList(),
          selected: '$cur月',
          displayOverrides: {'$thisMonth月': '本月', '$lastMonth月': '上月'},
          onTap: (label) => ref
              .read(selectedChartMonthProvider.notifier)
              .set(label.replaceAll('月', '')),
        );
      case ChartPeriod.year:
        final years = generateYearList();
        final cur = ref.watch(selectedYearProvider);
        final thisYear = '${now.year}年';
        final lastYear = '${now.year - 1}年';
        return _horizontalPicker(
          controller: _yearScrollCtrl,
          items: years.map((y) => '$y年').toList(),
          selected: '$cur年',
          displayOverrides: {thisYear: '今年', lastYear: '去年'},
          onTap: (label) => ref
              .read(selectedYearProvider.notifier)
              .set(label.replaceAll('年', '')),
        );
    }
  }

  Widget _horizontalPicker({
    required ScrollController controller,
    required List<String> items,
    required String selected,
    required ValueChanged<String> onTap,
    Map<String, String> displayOverrides = const {},
  }) {
    final screenW = MediaQuery.of(context).size.width;
    final double itemW = screenW / 5;
    return Container(
      color: AppColors.primary.withValues(alpha: 0.25),
      height: 38,
      child: ListView.builder(
        key: ValueKey(controller.hashCode),
        controller: controller,
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        itemBuilder: (_, i) {
          final isSel = !_pickerScrolling && items[i] == selected;
          final displayText = displayOverrides[items[i]] ?? items[i];
          return GestureDetector(
            onTap: () {
              if (items[i] == selected) return;
              setState(() => _pickerScrolling = true);
              final target = (i * itemW - screenW / 2 + itemW / 2).clamp(
                0.0,
                controller.position.maxScrollExtent,
              );
              controller
                  .animateTo(
                    target,
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeInOut,
                  )
                  .then((_) {
                    if (mounted) {
                      _pickerScrolling = false;
                      onTap(items[i]);
                    }
                  });
            },
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Expanded(
                  child: SizedBox(
                    width: itemW,
                    child: Center(
                      child: Text(
                        displayText,
                        overflow: TextOverflow.visible,
                        softWrap: false,
                        style: TextStyle(
                          fontSize: isSel ? 11 : 10,
                          fontWeight: isSel
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: isSel ? Colors.black87 : Colors.black45,
                        ),
                      ),
                    ),
                  ),
                ),
                if (isSel)
                  Container(
                    width: 65,
                    height: 3,
                    decoration: const BoxDecoration(color: Colors.black87),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ==================== 汇总 + 折线图 ====================
  Widget _buildSummaryAndChart(
    double total,
    List<BillItem> filtered,
    ChartPeriod period,
  ) {
    // 计算平均值
    int divisor;
    switch (period) {
      case ChartPeriod.week:
        divisor = 7;
      case ChartPeriod.month:
        final parts = ref.read(selectedChartMonthProvider).split('-');
        divisor = DateTime(int.parse(parts[0]), int.parse(parts[1]) + 1, 0).day;
      case ChartPeriod.year:
        divisor = 12;
    }
    final avg = divisor > 0 ? total / divisor : 0.0;
    final chartType = ref.read(chartTypeProvider);
    final isBalance = chartType == 'balance';
    final typeLabel = chartType == 'expense'
        ? '支出'
        : isBalance
            ? '结余'
            : '收入';

    // 构建数据点
    final dataMap = <int, double>{};
    double valueOf(BillItem b) => isBalance ? b.netAmount : b.amount;
    int xCount;
    String Function(int) labelFn;

    switch (period) {
      case ChartPeriod.week:
        xCount = 7;
        final w = ref.read(selectedWeekProvider);
        for (final b in filtered) {
          final d = DateTime.tryParse(b.date);
          if (d == null) continue;
          final idx = d.difference(w.startDate).inDays;
          if (idx >= 0 && idx < 7)
            dataMap[idx] = (dataMap[idx] ?? 0) + valueOf(b);
        }
        labelFn = (i) {
          final d = w.startDate.add(Duration(days: i));
          return '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
        };
      case ChartPeriod.month:
        final parts = ref.read(selectedChartMonthProvider).split('-');
        xCount = DateTime(int.parse(parts[0]), int.parse(parts[1]) + 1, 0).day;
        for (final b in filtered) {
          final d = DateTime.tryParse(b.date);
          if (d == null) continue;
          dataMap[d.day - 1] = (dataMap[d.day - 1] ?? 0) + valueOf(b);
        }
        labelFn = (i) => '${i + 1}';
      case ChartPeriod.year:
        xCount = 12;
        for (final b in filtered) {
          final d = DateTime.tryParse(b.date);
          if (d == null) continue;
          dataMap[d.month - 1] = (dataMap[d.month - 1] ?? 0) + valueOf(b);
        }
        labelFn = (i) => '${i + 1}月';
    }

    final spots = <FlSpot>[];
    for (int i = 0; i < xCount; i++) {
      spots.add(FlSpot(i.toDouble(), dataMap[i] ?? 0));
    }
    final bounds = chartYBounds(dataMap.values, allowNegative: isBalance);
    final hasData = bounds.hasData;
    final chartMinY = bounds.minY;
    final chartMaxY = bounds.maxY;
    double peak = 0;
    for (final value in dataMap.values) {
      if (value > peak) peak = value;
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 汇总
          Text(
            '总$typeLabel：${total.toStringAsFixed(2)}',
            style: const TextStyle(
              fontSize: 12,
              color: Colors.black87,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '平均值：${avg.toStringAsFixed(2)}',
            style: const TextStyle(
              fontSize: 11,
              color: Colors.black54,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          // 折线图 + 右侧最大值标签
          SizedBox(
            height: 160,
            child: LayoutBuilder(
              builder: (context, constraints) {
                // 计算maxY横线在图表中的Y位置，用于对齐标签
                // 图表区域高度 = SizedBox高度 - top padding - bottom reserved(22)
                final double topPad = 8;
                final chartAreaH = 180.0 - topPad - 22;
                final range = chartMaxY - chartMinY;
                final maxYRatio = hasData && range > 0
                    ? (peak - chartMinY) / range
                    : 0.0;
                final maxYTop = topPad + chartAreaH * (1 - maxYRatio);
                return Stack(
                  children: [
                    // 最大值标签（右侧，和maxY横线对齐）
                    if (hasData)
                      Positioned(
                        right: 0,
                        top: maxYTop - 24,
                        child: Text(
                          peak.toStringAsFixed(2),
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.black45,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    // 折线图
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: LineChart(
                        LineChartData(
                          minX: -0.3,
                          maxX: (xCount - 1).toDouble() + 0.3,
                          minY: chartMinY,
                          maxY: chartMaxY,
                          gridData: FlGridData(
                            show: true,
                            drawVerticalLine: false,
                            horizontalInterval: hasData
                                ? (peak > 0 ? peak : -chartMinY)
                                : chartMaxY,
                            getDrawingHorizontalLine: (value) {
                              return FlLine(
                                color: Colors.grey.shade300,
                                strokeWidth: 1.2,
                              );
                            },
                          ),
                          titlesData: FlTitlesData(
                            topTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            rightTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            leftTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: 22,
                                interval: 1,
                                getTitlesWidget: (value, meta) {
                                  final i = value.toInt();
                                  if (value != i.toDouble())
                                    return const SizedBox.shrink();
                                  if (i < 0 || i >= xCount)
                                    return const SizedBox.shrink();
                                  if (period == ChartPeriod.month &&
                                      xCount > 15) {
                                    if (i % 5 != 0 && i != xCount - 1)
                                      return const SizedBox.shrink();
                                  }
                                  return Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      labelFn(i),
                                      style: const TextStyle(
                                        fontSize: 10,
                                        color: Colors.black45,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                          borderData: FlBorderData(show: false),
                          lineBarsData: [
                            LineChartBarData(
                              spots: spots,
                              isCurved: false,
                              color: Colors.grey.shade500,
                              barWidth: 1.2,
                              dotData: FlDotData(
                                show: true,
                                getDotPainter: (spot, _, _, _) {
                                  final hasVal = isBalance
                                      ? spot.y != 0
                                      : spot.y > 0;
                                  return FlDotCirclePainter(
                                    radius: hasVal ? 4 : 2.5,
                                    color: hasVal
                                        ? AppColors.primary
                                        : Colors.grey.shade300,
                                    strokeWidth: hasVal ? 1.5 : 0.8,
                                    strokeColor: hasVal
                                        ? Colors.grey.shade600
                                        : Colors.grey.shade400,
                                  );
                                },
                              ),
                              belowBarData: BarAreaData(
                                show: hasData,
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    AppColors.primary.withValues(alpha: 0.35),
                                    AppColors.primary.withValues(alpha: 0.05),
                                  ],
                                ),
                              ),
                            ),
                          ],
                          lineTouchData: LineTouchData(
                            touchCallback:
                                (
                                  FlTouchEvent event,
                                  LineTouchResponse? response,
                                ) {
                                  if (event is FlTapUpEvent &&
                                      response?.lineBarSpots != null &&
                                      response!.lineBarSpots!.isNotEmpty) {
                                    final spot = response.lineBarSpots!.first;
                                    final idx = spot.x.toInt();
                                    if (idx >= 0 &&
                                        idx < xCount &&
                                        dataMap[idx] != null &&
                                        (isBalance
                                            ? dataMap[idx] != 0
                                            : dataMap[idx]! > 0)) {
                                      final topBills = _getTopBillsForSpot(
                                        idx,
                                        filtered,
                                        period,
                                        showAllBills: isBalance,
                                      );
                                      if (topBills.isNotEmpty) {
                                        _showTopBillsSheet(
                                          context,
                                          topBills,
                                          idx,
                                          period,
                                          typeLabel,
                                          isBalance,
                                        );
                                      }
                                    }
                                  }
                                },
                            touchTooltipData: LineTouchTooltipData(
                              getTooltipItems: (spots) => spots
                                  .map(
                                    (s) => LineTooltipItem(
                                      isBalance
                                          ? signedAmountText(s.y)
                                          : s.y.toStringAsFixed(2),
                                      const TextStyle(
                                        fontSize: 12,
                                        color: Colors.white,
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 2),
          const Divider(height: 1, thickness: 0.5),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  // ==================== 排行榜 ====================
  Widget _buildRankingList(
    List<BillItem> filtered,
    double total,
    String type,
    ChartPeriod period,
  ) {
    final map = <String, _RankItem>{};
    final billsByCategory = <String, List<BillItem>>{};
    for (final b in filtered) {
      final entry = map.putIfAbsent(
        b.category,
        () => _RankItem(category: b.category, iconId: b.iconId),
      );
      entry.amount += b.amount;
    }
    // 排行榜金额保持统计口径，展开后的账单明细只看当前钱包。
    for (final b in _currentWalletOnly(filtered)) {
      billsByCategory.putIfAbsent(b.category, () => []).add(b);
    }
    final list = map.values.toList()
      ..sort((a, b) => b.amount.compareTo(a.amount));
    final maxAmt = list.isNotEmpty ? list.first.amount : 1.0;
    final typeLabel = type == 'expense' ? '支出' : '收入';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: Text(
            '$typeLabel排行榜',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
        ),
        if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Center(
              child: Text(
                '暂无数据',
                style: TextStyle(color: Colors.black38, fontSize: 14),
              ),
            ),
          ),
        ...list.map((item) {
          final pct = total > 0 ? item.amount / total * 100 : 0.0;
          final ratio = maxAmt > 0 ? item.amount / maxAmt : 0.0;
          final icon = item.iconId < iconJson.length
              ? iconJson[item.iconId]
              : null;
          final isExpanded = _expandedCategoryByPeriod[period] == item.category;
          final childBills =
              [...(billsByCategory[item.category] ?? const <BillItem>[])]
                ..sort((a, b) {
                  final amountCompare = b.amount.compareTo(a.amount);
                  if (amountCompare != 0) return amountCompare;
                  final sortCompare = b.sortAt.compareTo(a.sortAt);
                  if (sortCompare != 0) return sortCompare;
                  return b.date.compareTo(a.date);
                });
          final topChildBills = childBills.take(20).toList();
          // 涨跌对比
          final prevAmt = _prevPeriodByCategory[item.category];
          Widget? trendIcon;
          if (prevAmt != null && prevAmt > 0) {
            final isUp = item.amount > prevAmt;
            final isDown = item.amount < prevAmt;
            // 支出：上升红色，下降绿色；收入：上升绿色，下降红色
            final upColor = type == 'expense'
                ? const Color(0xFFFF6B6B)
                : const Color(0xFF4CAF50);
            final downColor = type == 'expense'
                ? const Color(0xFF4CAF50)
                : const Color(0xFFFF6B6B);
            if (isUp) {
              trendIcon = _trendBadge(Icons.arrow_upward, upColor);
            } else if (isDown) {
              trendIcon = _trendBadge(Icons.arrow_downward, downColor);
            }
          }
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              decoration: BoxDecoration(
                color: isExpanded
                    ? AppColors.primaryLight.withValues(alpha: 0.85)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: [
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        setState(() {
                          _expandedCategoryByPeriod[period] = isExpanded
                              ? null
                              : item.category;
                        });
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: _buildRankRow(
                          icon: icon != null
                              ? Image.asset(
                                  iconPath(icon.iconL),
                                  errorBuilder: (_, _, _) => const Icon(
                                    Icons.category_outlined,
                                    size: 20,
                                    color: Colors.black38,
                                  ),
                                )
                              : const Icon(
                                  Icons.category_outlined,
                                  size: 20,
                                  color: Colors.black38,
                                ),
                          title: item.category,
                          percentageText: '${pct.toStringAsFixed(1)}%',
                          amountText: _fmtAmount(item.amount),
                          ratio: ratio,
                          trendIcon: trendIcon,
                        ),
                      ),
                    ),
                  ),
                  if (isExpanded) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Divider(
                        height: 1,
                        thickness: 0.6,
                        color: Colors.black.withValues(alpha: 0.08),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 6, 12, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(bottom: 8),
                            child: Text(
                              '类别排行榜（前20）',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Colors.black54,
                              ),
                            ),
                          ),
                          ..._buildChildRankRows(
                            childBills: topChildBills,
                            categoryTotal: item.amount,
                            icon: icon,
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        }),
        const SizedBox(height: 80),
      ],
    );
  }

  List<Widget> _buildChildRankRows({
    required List<BillItem> childBills,
    required double categoryTotal,
    required dynamic icon,
  }) {
    final maxChildAmount = childBills.isNotEmpty
        ? childBills.first.amount
        : 1.0;
    return [
      for (var index = 0; index < childBills.length; index++) ...[
        _buildRankRow(
          iconBoxSize: 30,
          iconPadding: 3,
          titleFontSize: 12,
          percentageFontSize: 10,
          amountFontSize: 11.5,
          progressHeight: 4,
          icon: icon != null
              ? Image.asset(
                  iconPath(icon.iconL),
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.category_outlined,
                    size: 16,
                    color: Colors.black38,
                  ),
                )
              : const Icon(
                  Icons.category_outlined,
                  size: 16,
                  color: Colors.black38,
                ),
          title: _noteLabel(childBills[index].note),
          percentageText:
              '${(categoryTotal > 0 ? childBills[index].amount / categoryTotal * 100 : 0).toStringAsFixed(1)}%',
          amountText: _fmtAmount(childBills[index].amount),
          ratio: maxChildAmount > 0
              ? childBills[index].amount / maxChildAmount
              : 0.0,
          thirdLineText: _billDateLabel(childBills[index].date),
        ),
        if (index != childBills.length - 1)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Divider(
              height: 1,
              thickness: 0.4,
              color: Colors.black.withValues(alpha: 0.06),
            ),
          ),
      ],
    ];
  }

  Widget _buildRankRow({
    required Widget icon,
    required String title,
    required String percentageText,
    required String amountText,
    required double ratio,
    Widget? trendIcon,
    double iconBoxSize = 36,
    double titleFontSize = 13,
    double percentageFontSize = 11,
    double amountFontSize = 12.5,
    double progressHeight = 5,
    double iconPadding = 4,
    String? thirdLineText,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: iconBoxSize,
          height: iconBoxSize,
          decoration: BoxDecoration(
            color: Colors.grey.shade100,
            borderRadius: BorderRadius.circular(iconBoxSize >= 36 ? 8 : 7),
          ),
          child: Padding(padding: EdgeInsets.all(iconPadding), child: icon),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (trendIcon != null) ...[
                    trendIcon,
                    const SizedBox(width: 4),
                  ],
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: titleFontSize,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    percentageText,
                    style: TextStyle(
                      fontSize: percentageFontSize,
                      color: Colors.black38,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    amountText,
                    style: TextStyle(
                      fontSize: amountFontSize,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: ratio.clamp(0.0, 1.0),
                  minHeight: progressHeight,
                  backgroundColor: Colors.grey.shade100,
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    AppColors.primary,
                  ),
                ),
              ),
              if (thirdLineText != null) ...[
                const SizedBox(height: 5),
                Text(
                  thirdLineText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.left,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: Colors.black45,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _trendBadge(IconData iconData, Color color) {
    return Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
      child: Icon(iconData, size: 10, color: Colors.white),
    );
  }

  // ==================== 点击数据点：该周期账单 ====================
  List<BillItem> _getTopBillsForSpot(
    int spotIdx,
    List<BillItem> filtered,
    ChartPeriod period, {
    bool showAllBills = false,
  }) {
    String datePrefix;
    switch (period) {
      case ChartPeriod.week:
        final w = ref.read(selectedWeekProvider);
        final d = w.startDate.add(Duration(days: spotIdx));
        datePrefix =
            '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      case ChartPeriod.month:
        final parts = ref.read(selectedChartMonthProvider).split('-');
        final day = (spotIdx + 1).toString().padLeft(2, '0');
        datePrefix = '${parts[0]}-${parts[1]}-$day';
      case ChartPeriod.year:
        final y = ref.read(selectedYearProvider);
        datePrefix = '$y-${(spotIdx + 1).toString().padLeft(2, '0')}';
    }
    return billsForChartSpot(
      bills: _currentWalletOnly(filtered),
      datePrefix: datePrefix,
      limitToTop3: !showAllBills,
    );
  }

  /// 明细列表只保留当前钱包的账单；统计汇总仍使用完整数据。
  List<BillItem> _currentWalletOnly(List<BillItem> bills) {
    final walletId = ref.read(currentWalletIdProvider).value;
    if (walletId == null) return bills;
    return bills.where((bill) => bill.walletId == walletId).toList();
  }

  void _showTopBillsSheet(
    BuildContext context,
    List<BillItem> topBills,
    int spotIdx,
    ChartPeriod period,
    String typeLabel,
    bool isBalance,
  ) {
    String dateLabel;
    switch (period) {
      case ChartPeriod.week:
        final w = ref.read(selectedWeekProvider);
        final d = w.startDate.add(Duration(days: spotIdx));
        dateLabel = '${d.month}月${d.day}日';
      case ChartPeriod.month:
        final parts = ref.read(selectedChartMonthProvider).split('-');
        dateLabel = '${int.parse(parts[1])}月${spotIdx + 1}日';
      case ChartPeriod.year:
        dateLabel = '${spotIdx + 1}月';
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 标题行
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  isBalance
                      ? '$dateLabel $typeLabel：全部账单'
                      : '$dateLabel $typeLabel Top${topBills.length}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isBalance
                      ? '净额 ${signedAmountText(topBills.fold<double>(0, (s, b) => s + b.netAmount))} 元'
                      : '共 ${topBills.fold<double>(0, (s, b) => s + b.amount).toStringAsFixed(2)} 元',
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 12),
                // 账单列表
                ...List.generate(topBills.length, (i) {
                  final bill = topBills[i];
                  final icon = bill.iconId < iconJson.length
                      ? iconJson[bill.iconId]
                      : null;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        // 排名
                        SizedBox(
                          width: 22,
                          child: Text(
                            '${i + 1}.',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: i == 0
                                  ? AppColors.primary
                                  : Colors.black54,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // 类别图标
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight.withValues(
                              alpha: 0.3,
                            ),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: icon != null
                              ? Padding(
                                  padding: const EdgeInsets.all(5),
                                  child: Image.asset(
                                    iconPath(icon.iconL),
                                    errorBuilder: (_, _, _) => const Icon(
                                      Icons.category_outlined,
                                      size: 18,
                                      color: Colors.black45,
                                    ),
                                  ),
                                )
                              : const Icon(
                                  Icons.category_outlined,
                                  size: 18,
                                  color: Colors.black45,
                                ),
                        ),
                        const SizedBox(width: 10),
                        // 类别 + 备注 + 日期
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                bill.category,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              if (_noteLabel(bill.note) != '无备注')
                                Text(
                                  _noteLabel(bill.note),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey.shade500,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              Text(
                                _billDateLabel(bill.date),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey.shade400,
                                ),
                              ),
                              const SizedBox(height: 4),
                              PaymentMethodBadge(method: bill.paymentMethod),
                            ],
                          ),
                        ),
                        // 金额
                        Text(
                          isBalance
                              ? '${signedAmountText(bill.netAmount)} 元'
                              : '${_fmtAmount(bill.amount)} 元',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );
  }

  String _fmtAmount(double v) {
    if (v == v.roundToDouble() && v < 100000) return v.toInt().toString();
    if (v >= 100000) return v.toStringAsFixed(0);
    return v.toStringAsFixed(v >= 1000 ? 1 : 2);
  }

  String _noteLabel(String note) {
    final trimmed = note.trim();
    return trimmed.isEmpty ? '无备注' : trimmed;
  }

  String _billDateLabel(String date) {
    final trimmed = date.trim();
    if (trimmed.length >= 10) return trimmed.substring(0, 10);
    return trimmed;
  }
}

class _RankItem {
  final String category;
  final int iconId;
  double amount = 0;
  _RankItem({required this.category, required this.iconId});
}
