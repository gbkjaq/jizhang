import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/wallet_item.dart';
import '../providers/bill_provider.dart';
import '../providers/wallet_provider.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';

Future<void> showWalletSwitcherSheet(BuildContext context, WidgetRef ref) async {
  var metric = 'balance';
  var scope = 'month'; // month | all
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      return Padding(
        padding: EdgeInsets.only(
          left: 12,
          right: 12,
          bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 12,
        ),
        child: StatefulBuilder(
          builder: (context, setState) {
            return Consumer(
              builder: (context, ref, _) {
                final walletsAsync = ref.watch(walletsProvider);
                final currentWalletId = ref.watch(currentWalletIdProvider).value;
                final summaries = (scope == 'month'
                        ? ref.watch(walletMonthlySummaryProvider).value
                        : ref.watch(walletAllTimeSummaryProvider).value) ??
                    const <String, WalletMonthlySummary>{};

                return Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFF7F8FA),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  child: SafeArea(
                    top: false,
                    child: walletsAsync.when(
                      loading: () => const SizedBox(
                        height: 220,
                        child: Center(child: CircularProgressIndicator()),
                      ),
                      error: (e, _) => SizedBox(
                        height: 220,
                        child: Center(child: Text('加载失败: $e')),
                      ),
                      data: (wallets) {
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Center(
                              child: Container(
                                width: 40,
                                height: 4,
                                decoration: BoxDecoration(
                                  color: Colors.black12,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    '钱包',
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                                _ScopeChip(
                                  label: '本月',
                                  selected: scope == 'month',
                                  onTap: () => setState(() => scope = 'month'),
                                ),
                                const SizedBox(width: 8),
                                _ScopeChip(
                                  label: '全部',
                                  selected: scope == 'all',
                                  onTap: () => setState(() => scope = 'all'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              scope == 'month' ? '统计当前月份' : '统计全部时间',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: const Color(0xFFECEEF2)),
                              ),
                              child: Row(
                                children: [
                                  _MetricTab(
                                    label: '收入',
                                    selected: metric == 'income',
                                    onTap: () => setState(() => metric = 'income'),
                                  ),
                                  _MetricTab(
                                    label: '支出',
                                    selected: metric == 'expense',
                                    onTap: () => setState(() => metric = 'expense'),
                                  ),
                                  _MetricTab(
                                    label: '结余',
                                    selected: metric == 'balance',
                                    onTap: () => setState(() => metric = 'balance'),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            Flexible(
                              child: ListView.separated(
                                shrinkWrap: true,
                                itemCount: wallets.length,
                                separatorBuilder: (_, __) => const SizedBox(height: 10),
                                itemBuilder: (context, index) {
                                  final wallet = wallets[index];
                                  return _WalletCard(
                                    wallet: wallet,
                                    isCurrent: wallet.id == currentWalletId,
                                    metric: metric,
                                    summary: summaries[wallet.id] ??
                                        const WalletMonthlySummary(),
                                    onSelect: () async {
                                      await ref
                                          .read(currentWalletIdProvider.notifier)
                                          .setWallet(wallet.id);
                                      if (sheetContext.mounted) {
                                        Navigator.pop(sheetContext);
                                      }
                                    },
                                    onToggleInclude: (v) async {
                                      await ref
                                          .read(currentWalletIdProvider.notifier)
                                          .setWalletIncludedInTotal(wallet.id, v);
                                    },
                                    onRename: () async {
                                      final name = await _askWalletName(
                                        context,
                                        title: '重命名钱包',
                                        confirmLabel: '保存',
                                        currentName: wallet.name,
                                      );
                                      if (name == null || name.trim().isEmpty) return;
                                      await ref
                                          .read(currentWalletIdProvider.notifier)
                                          .renameWallet(wallet.id, name);
                                    },
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: 14),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.primaryDark,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                onPressed: () async {
                                  final name = await _askWalletName(context);
                                  if (name == null || name.trim().isEmpty) return;
                                  await ref
                                      .read(currentWalletIdProvider.notifier)
                                      .createWallet(name.trim());
                                  if (sheetContext.mounted) Navigator.pop(sheetContext);
                                },
                                icon: const Icon(Icons.add),
                                label: const Text('新建钱包'),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                );
              },
            );
          },
        ),
      );
    },
  );
}

class _ScopeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ScopeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.primaryDark : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppColors.primaryDark : const Color(0xFFDDE1E8),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _MetricTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _MetricTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFFEAF8F4) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? AppColors.primaryDark : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _WalletCard extends StatelessWidget {
  final WalletItem wallet;
  final bool isCurrent;
  final String metric;
  final WalletMonthlySummary summary;
  final VoidCallback onSelect;
  final Future<void> Function(bool) onToggleInclude;
  final VoidCallback onRename;

  const _WalletCard({
    required this.wallet,
    required this.isCurrent,
    required this.metric,
    required this.summary,
    required this.onSelect,
    required this.onToggleInclude,
    required this.onRename,
  });

  @override
  Widget build(BuildContext context) {
    final value = switch (metric) {
      'income' => summary.income,
      'expense' => summary.expense,
      _ => summary.balance,
    };

    final isBalance = metric == 'balance';
    final valueText = _formatValue(value, isBalance: isBalance);
    final valueColor = isBalance
        ? (value > 0
            ? const Color(0xFF15936F)
            : value < 0
                ? const Color(0xFFE53935)
                : AppColors.textSecondary)
        : (metric == 'expense'
            ? AppColors.textPrimary
            : AppColors.textPrimary);

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onSelect,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isCurrent ? AppColors.primaryDark : const Color(0xFFECEEF2),
              width: isCurrent ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                isCurrent ? Icons.radio_button_checked : Icons.radio_button_off,
                color: isCurrent ? AppColors.primaryDark : const Color(0xFFBFC5D0),
                size: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            wallet.name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        if (isCurrent) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEAF8F4),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              '当前',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primaryDark,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      valueText,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: valueColor,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 24,
                    width: 24,
                    child: Checkbox(
                      value: wallet.includeInTotal,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                      activeColor: AppColors.primaryDark,
                      onChanged: (v) => onToggleInclude(v ?? true),
                    ),
                  ),
                  const Text(
                    '计入统计',
                    style: TextStyle(fontSize: 10, color: AppColors.textSecondary),
                  ),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.edit_outlined, size: 20),
                tooltip: '改名',
                color: AppColors.textSecondary,
                onPressed: onRename,
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatValue(double value, {required bool isBalance}) {
    if (isBalance) {
      if (value > 0) return '+¥${formatAmount(value)}';
      if (value < 0) return '-¥${formatAmount(value.abs())}';
      return '¥0';
    }
    return '¥${formatAmount(value.abs())}';
  }
}

Future<String?> _askWalletName(
  BuildContext context, {
  String title = '新建钱包',
  String confirmLabel = '确定',
  String currentName = '',
}) async {
  final controller = TextEditingController(text: currentName);
  return showDialog<String>(
    context: context,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (context, setState) {
          return AlertDialog(
            title: Text(title),
            content: TextField(
              controller: controller,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: '例如：钱包2',
                filled: true,
                fillColor: const Color(0xFFF7F8FA),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('取消'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryDark,
                  foregroundColor: Colors.white,
                ),
                onPressed: controller.text.trim().isEmpty
                    ? null
                    : () => Navigator.pop(dialogContext, controller.text),
                child: Text(confirmLabel),
              ),
            ],
          );
        },
      );
    },
  );
}