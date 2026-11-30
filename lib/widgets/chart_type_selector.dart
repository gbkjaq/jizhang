import 'package:flutter/material.dart';

/// 图表顶部指标切换：收入 / 支出 / 结余。
class ChartTypeSelector extends StatelessWidget {
  const ChartTypeSelector({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<String>(
      segments: const [
        ButtonSegment(value: 'income', label: Text('收入')),
        ButtonSegment(value: 'expense', label: Text('支出')),
        ButtonSegment(value: 'balance', label: Text('结余')),
      ],
      selected: {value},
      onSelectionChanged: (selection) {
        if (selection.isNotEmpty) onChanged(selection.first);
      },
      style: SegmentedButton.styleFrom(
        foregroundColor: Colors.black87,
        selectedForegroundColor: Colors.black87,
        backgroundColor: Colors.white.withValues(alpha: 0.5),
        selectedBackgroundColor: Colors.white,
        side: const BorderSide(color: Color(0xFFE2E2E2)),
      ),
    );
  }
}
