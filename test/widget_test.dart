import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:ledger_flutter/db/database_helper.dart';
import 'package:ledger_flutter/main.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  Directory? tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ledger_app_test_');
    DatabaseHelper.overrideDatabasePathForTest(
      p.join(tempDir!.path, 'ledger.db'),
    );
    await DatabaseHelper.resetForTest();
  });

  tearDown(() async {
    await DatabaseHelper.resetForTest();
    DatabaseHelper.overrideDatabasePathForTest(null);
    if (tempDir != null && await tempDir!.exists()) {
      await tempDir!.delete(recursive: true);
    }
  });

  testWidgets('app shows asset manager quick action', (tester) async {
    // 页面初始化会访问 sqflite，需在真实事件循环中完成，避免测试留下 pending timer。
    await tester.runAsync(() async {
      await tester.pumpWidget(const ProviderScope(child: MyApp()));
      await Future<void>.delayed(const Duration(milliseconds: 800));
    });
    await tester.pump();

    expect(find.text('资产管家'), findsWidgets);
    expect(find.text('账单'), findsWidgets);
    expect(find.text('预算'), findsWidgets);
  });
}
