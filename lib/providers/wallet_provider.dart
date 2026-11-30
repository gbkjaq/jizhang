import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/database_helper.dart';
import '../models/wallet_item.dart';

final walletsProvider = FutureProvider<List<WalletItem>>((ref) async {
  return DatabaseHelper.instance.getWallets();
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
