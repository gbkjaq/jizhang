import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:ledger_flutter/db/database_helper.dart';
import 'package:ledger_flutter/models/bill_item.dart';
import 'package:ledger_flutter/providers/bill_provider.dart';
import 'package:ledger_flutter/providers/wallet_provider.dart';

BillItem _bill({
  required String id,
  required String walletId,
  required String type,
  required double amount,
  required String date,
}) {
  return BillItem(
    id: id,
    walletId: walletId,
    type: type,
    amount: amount,
    category: '测试',
    note: '',
    date: date,
    sortAt: date,
    iconId: 0,
    createdAt: date,
    updatedAt: date,
  );
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  Directory? tempDir;
  late String month;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ledger_wallet_include_test_');
    DatabaseHelper.overrideDatabasePathForTest(
      p.join(tempDir!.path, 'ledger.db'),
    );
    await DatabaseHelper.resetForTest();
    final now = DateTime.now();
    month = '${now.year}-${now.month.toString().padLeft(2, '0')}';
  });

  tearDown(() async {
    await DatabaseHelper.resetForTest();
    DatabaseHelper.overrideDatabasePathForTest(null);
    if (tempDir != null && await tempDir!.exists()) {
      await tempDir!.delete(recursive: true);
    }
  });

  test('new wallets default to included in total', () async {
    final wallets = await DatabaseHelper.instance.getWallets();
    expect(wallets.single.includeInTotal, isTrue);
  });

  test('setWalletIncludedInTotal persists flag', () async {
    final wallet = (await DatabaseHelper.instance.getWallets()).single;
    await DatabaseHelper.instance.setWalletIncludedInTotal(wallet.id, false);
    final updated = (await DatabaseHelper.instance.getWallets()).single;
    expect(updated.includeInTotal, isFalse);
  });

  test('getBillsByMonth filters by included wallet ids', () async {
    final db = DatabaseHelper.instance;
    await db.createWallet('钱包2');
    await db.insertBill(_bill(
      id: 'b1',
      walletId: BillItem.defaultWalletId,
      type: 'expense',
      amount: 10,
      date: '$month-01 10:00:00',
    ));
    await db.insertBill(_bill(
      id: 'b2',
      walletId: 'wallet_2',
      type: 'expense',
      amount: 20,
      date: '$month-02 10:00:00',
    ));

    final bills = await db.getBillsByMonth(
      month,
      walletIds: [BillItem.defaultWalletId],
    );
    expect(bills.map((b) => b.id), ['b1']);
  });

  test('monthly summaries respect included wallet ids', () async {
    final db = DatabaseHelper.instance;
    await db.createWallet('钱包2');
    await db.insertBill(_bill(
      id: 'b1',
      walletId: BillItem.defaultWalletId,
      type: 'income',
      amount: 100,
      date: '$month-01 10:00:00',
    ));
    await db.insertBill(_bill(
      id: 'b2',
      walletId: 'wallet_2',
      type: 'expense',
      amount: 30,
      date: '$month-02 10:00:00',
    ));

    final income = await db.getMonthlyIncome(
      month,
      walletIds: [BillItem.defaultWalletId],
    );
    final expense = await db.getMonthlyExpense(
      month,
      walletIds: [BillItem.defaultWalletId],
    );
    expect(income, 100);
    expect(expense, 0);
  });

  test('walletMonthlySummaryProvider data source groups all wallets', () async {
    // getMonthlySummariesByWallet returns all wallets; inclusion is a UI/filter concern.
    final db = DatabaseHelper.instance;
    await db.createWallet('钱包2');
    await db.insertBill(_bill(
      id: 'b1',
      walletId: BillItem.defaultWalletId,
      type: 'income',
      amount: 100,
      date: '$month-01 10:00:00',
    ));
    final summaries = await db.getMonthlySummariesByWallet(month);
    expect(summaries.containsKey(BillItem.defaultWalletId), isTrue);
  });

  test('detail bill list only shows the current wallet bills', () async {
    final db = DatabaseHelper.instance;
    final otherWallet = await db.createWallet('钱包2');
    await db.insertBill(
      _bill(
        id: 'b1',
        walletId: BillItem.defaultWalletId,
        type: 'expense',
        amount: 10,
        date: '$month-01 10:00:00',
      ),
    );
    await db.insertBill(
      _bill(
        id: 'b2',
        walletId: otherWallet.id,
        type: 'expense',
        amount: 20,
        date: '$month-02 10:00:00',
      ),
    );

    final container = ProviderContainer();
    addTearDown(container.dispose);

    final statsIds = await container.read(
      effectiveStatsWalletIdsProvider.future,
    );
    expect(statsIds.toSet(), {BillItem.defaultWalletId, otherWallet.id});

    final bills = await container.read(billListProvider.future);
    expect(bills.map((b) => b.id), ['b1']);
  });

  test('switching wallet isolates the detail list to that wallet', () async {
    final db = DatabaseHelper.instance;
    final otherWallet = await db.createWallet('钱包2');
    await db.insertBill(
      _bill(
        id: 'b1',
        walletId: BillItem.defaultWalletId,
        type: 'expense',
        amount: 10,
        date: '$month-01 10:00:00',
      ),
    );
    await db.insertBill(
      _bill(
        id: 'b2',
        walletId: otherWallet.id,
        type: 'expense',
        amount: 20,
        date: '$month-02 10:00:00',
      ),
    );

    final container = ProviderContainer();
    addTearDown(container.dispose);

    final initialBills = await container.read(billListProvider.future);
    expect(initialBills.map((b) => b.id), ['b1']);

    await container
        .read(currentWalletIdProvider.notifier)
        .setWallet(otherWallet.id);

    final switchedBills = await container.read(billListProvider.future);
    expect(switchedBills.map((b) => b.id), ['b2']);
  });

  test('unchecked wallet is visible only after switching to it', () async {
    final db = DatabaseHelper.instance;
    final otherWallet = await db.createWallet('钱包2');
    await db.setWalletIncludedInTotal(otherWallet.id, false);
    await db.insertBill(
      _bill(
        id: 'b1',
        walletId: BillItem.defaultWalletId,
        type: 'expense',
        amount: 10,
        date: '$month-01 10:00:00',
      ),
    );
    await db.insertBill(
      _bill(
        id: 'b2',
        walletId: otherWallet.id,
        type: 'expense',
        amount: 20,
        date: '$month-02 10:00:00',
      ),
    );

    final container = ProviderContainer();
    addTearDown(container.dispose);

    final initialBills = await container.read(billListProvider.future);
    expect(initialBills.map((b) => b.id), ['b1']);
    final initialStatsIds = await container.read(
      effectiveStatsWalletIdsProvider.future,
    );
    expect(initialStatsIds, [BillItem.defaultWalletId]);

    await container
        .read(currentWalletIdProvider.notifier)
        .setWallet(otherWallet.id);

    final switchedBills = await container.read(billListProvider.future);
    expect(switchedBills.map((b) => b.id), ['b2']);
    final switchedStatsIds = await container.read(
      effectiveStatsWalletIdsProvider.future,
    );
    expect(switchedStatsIds, [otherWallet.id]);
  });
}
