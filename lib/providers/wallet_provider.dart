import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/database_helper.dart';
import '../models/wallet_item.dart';

final walletsProvider = FutureProvider<List<WalletItem>>((ref) async {
  return DatabaseHelper.instance.getWallets();
});

/// 参与统计的钱包 ID 列表（includeInTotal == true）
final includedWalletIdsProvider = FutureProvider<List<String>>((ref) async {
  final wallets = await ref.watch(walletsProvider.future);
  return wallets.where((w) => w.includeInTotal).map((w) => w.id).toList();
});

/// 当前统计范围：
/// - 当前钱包已勾选“计入统计”：汇总所有勾选钱包
/// - 当前钱包未勾选：仅统计当前钱包
final effectiveStatsWalletIdsProvider = FutureProvider<List<String>>((ref) async {
  final currentWalletId = await ref.watch(currentWalletIdProvider.future);
  final wallets = await ref.watch(walletsProvider.future);
  final current = wallets.where((w) => w.id == currentWalletId).toList();
  final isIncluded = current.isNotEmpty ? current.first.includeInTotal : true;
  if (!isIncluded) return [currentWalletId];
  return wallets.where((w) => w.includeInTotal).map((w) => w.id).toList();
});

class CurrentWalletNotifier extends AsyncNotifier<String> {
  final _db = DatabaseHelper.instance;

  @override
  Future<String> build() async {
    return _db.getCurrentWalletId();
  }

  Future<void> setWallet(String walletId) async {
    await _db.setCurrentWalletId(walletId);
    ref.invalidateSelf();
    ref.invalidate(walletsProvider);
  }

  Future<WalletItem> createWallet(String name) async {
    final wallet = await _db.createWallet(name);
    await _db.setCurrentWalletId(wallet.id);
    ref.invalidateSelf();
    ref.invalidate(walletsProvider);
    return wallet;
  }

  Future<void> renameWallet(String walletId, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('钱包名称不能为空');
    await _db.renameWallet(walletId, trimmed);
    ref.invalidate(walletsProvider);
    ref.invalidate(currentWalletProvider);
  }

  Future<void> setWalletIncludedInTotal(String walletId, bool included) async {
    await _db.setWalletIncludedInTotal(walletId, included);
    ref.invalidate(walletsProvider);
  }
}

final currentWalletIdProvider =
    AsyncNotifierProvider<CurrentWalletNotifier, String>(
      CurrentWalletNotifier.new,
    );

final currentWalletProvider = FutureProvider<WalletItem?>((ref) async {
  final walletId = await ref.watch(currentWalletIdProvider.future);
  final wallets = await DatabaseHelper.instance.getWallets();
  for (final wallet in wallets) {
    if (wallet.id == walletId) return wallet;
  }
  return null;
});
