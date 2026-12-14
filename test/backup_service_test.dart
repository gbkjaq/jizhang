import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:ledger_flutter/db/database_helper.dart';
import 'package:ledger_flutter/services/export_service.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  Directory? tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'ledger_backup_service_test_',
    );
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

  test('last backup time is empty before any export', () async {
    expect(await ExportService().getLastBackupAt(), isNull);
  });

  test('markBackupCompleted persists backup time in settings', () async {
    final service = ExportService();
    final backupAt = DateTime(2026, 12, 14, 18, 30);

    await service.markBackupCompleted(at: backupAt);

    expect(await service.getLastBackupAt(), backupAt);
    expect(
      await DatabaseHelper.instance.getSetting('last_backup_at'),
      backupAt.toIso8601String(),
    );
  });
}
