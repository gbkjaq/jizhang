import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:ledger_flutter/db/database_helper.dart';
import 'package:ledger_flutter/models/bill_item.dart';
import 'package:ledger_flutter/models/wallet_item.dart';
import 'package:ledger_flutter/providers/bill_provider.dart';
import 'package:ledger_flutter/providers/wallet_provider.dart';
import 'package:ledger_flutter/services/import_service.dart';
import 'package:ledger_flutter/widgets/wallet_switcher_sheet.dart';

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

class _SheetHost extends ConsumerWidget {
  const _SheetHost();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: Center(
        child: ElevatedButton(
          onPressed: () => showWalletSwitcherSheet(context, ref),
          child: const Text('open'),
        ),
      ),
    );
  }
}

class _FakeCurrentWalletNotifier extends CurrentWalletNotifier {
  @override
  Future<String> build() async => BillItem.defaultWalletId;
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  Directory? tempDir;
  late String month;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ledger_wallet_stats_test_');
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

  test('renameWallet persists trimmed name and updates timestamp', () async {
    final before = (await DatabaseHelper.instance.getWallets()).single;

    await DatabaseHelper.instance.renameWallet(before.id, '  日常钱包  ');

    final after = (await DatabaseHelper.instance.getWallets()).single;
    expect(after.id, before.id);
    expect(after.name, '日常钱包');
    expect(
      DateTime.parse(after.updatedAt).isBefore(DateTime.parse(before.updatedAt)),
      isFalse,
    );
  });

  test('monthly summaries aggregate each wallet separately for the month',
      () async {
    await DatabaseHelper.instance.insertBill(_bill(
      id: 'b_default_income',
      walletId: BillItem.defaultWalletId,
      type: 'income',
      amount: 100,
      date: '$month-05 10:00:00',
    ));
    await DatabaseHelper.instance.insertBill(_bill(
      id: 'b_default_expense',
      walletId: BillItem.defaultWalletId,
      type: 'expense',
      amount: 30,
      date: '$month-06 10:00:00',
    ));
    await DatabaseHelper.instance.createWallet('钱包2');
    await DatabaseHelper.instance.insertBill(_bill(
      id: 'b_other_income',
      walletId: 'wallet_2',
      type: 'income',
      amount: 200,
      date: '$month-07 10:00:00',
    ));
    await DatabaseHelper.instance.insertBill(_bill(
      id: 'b_other_month',
      walletId: 'wallet_2',
      type: 'income',
      amount: 999,
      date: '2020-01-07 10:00:00',
    ));

    final summaries =
        await DatabaseHelper.instance.getMonthlySummariesByWallet(month);

    expect(summaries[BillItem.defaultWalletId]!.income, 100);
    expect(summaries[BillItem.defaultWalletId]!.expense, 30);
    expect(summaries['wallet_2']!.income, 200);
    expect(summaries['wallet_2']!.expense, 0);
    expect(summaries.containsKey('wallet_missing'), isFalse);
  });

  test('balance subtracts a positive expense', () {
    expect(const WalletMonthlySummary(income: 100, expense: 30).balance, 70);
  });

  test('balance adds a negative expense', () {
    expect(const WalletMonthlySummary(income: 100, expense: -30).balance, 70);
  });

  test('legacy backup without wallet fields still imports into monthly stats',
      () async {
    final legacyJson = jsonEncode({
      'bills': [
        {
          'id': 'legacy_1',
          'type': 'income',
          'amount': 80,
          'category': '工资',
          'note': '',
          'date': '$month-03 09:00:00',
          'icon_id': 1,
        },
      ],
    });

    final result = await ImportService().importFromJson(legacyJson);

    expect(result.insertedBills, 1);
    final summaries =
        await DatabaseHelper.instance.getMonthlySummariesByWallet(month);
    expect(summaries[BillItem.defaultWalletId]!.income, 80);
    expect(summaries[BillItem.defaultWalletId]!.expense, 0);
  });

  test('renaming through wallet provider refreshes wallet consumers', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await container.read(walletsProvider.future);
    await container
        .read(currentWalletIdProvider.notifier)
        .renameWallet(BillItem.defaultWalletId, '旅行钱包');

    final wallets = await container.read(walletsProvider.future);
    expect(wallets.single.name, '旅行钱包');
    final current = await container.read(currentWalletProvider.future);
    expect(current!.name, '旅行钱包');
  });

  testWidgets('wallet switcher toggles income, expense and balance values',
      (tester) async {
    const wallet = WalletItem(
      id: BillItem.defaultWalletId,
      name: '钱包1',
      createdAt: '',
      updatedAt: '',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          walletsProvider.overrideWithValue(const AsyncValue.data([wallet])),
          currentWalletProvider.overrideWithValue(
            const AsyncValue.data(wallet),
          ),
          currentWalletIdProvider.overrideWith(_FakeCurrentWalletNotifier.new),
          walletMonthlySummaryProvider.overrideWithValue(
            const AsyncValue.data({
              BillItem.defaultWalletId: WalletMonthlySummary(
                income: 100,
                expense: 30,
              ),
            }),
          ),
        ],
        child: const MaterialApp(home: _SheetHost()),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('收入'), findsOneWidget);
    expect(find.text('支出'), findsOneWidget);
    expect(find.text('结余'), findsOneWidget);
    // 打开弹层默认展示结余：收入 100 - 支出 30 = 70
    expect(find.text('+¥70'), findsOneWidget);
    expect(find.text('¥100'), findsNothing);

    await tester.tap(find.text('收入'));
    await tester.pumpAndSettle();
    expect(find.text('¥100'), findsOneWidget);

    await tester.tap(find.text('支出'));
    await tester.pumpAndSettle();
    expect(find.text('¥30'), findsOneWidget);

    await tester.tap(find.text('结余'));
    await tester.pumpAndSettle();
    expect(find.text('+¥70'), findsOneWidget);
  });
}
