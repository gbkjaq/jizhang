import 'package:flutter_test/flutter_test.dart';

import 'package:ledger_flutter/utils/backup_status.dart';

void main() {
  final now = DateTime(2026, 12, 14, 18, 30);

  test('never backed up needs a reminder', () {
    expect(BackupStatus.needsBackup(null, now: now), isTrue);
    expect(BackupStatus.lastBackupLabel(null), '还没有备份过');
  });

  test('backup older than seven days needs a reminder', () {
    final lastBackupAt = now.subtract(const Duration(days: 8));

    expect(BackupStatus.needsBackup(lastBackupAt, now: now), isTrue);
  });

  test('recent backup does not need a reminder', () {
    final lastBackupAt = now.subtract(const Duration(days: 6));

    expect(BackupStatus.needsBackup(lastBackupAt, now: now), isFalse);
    expect(BackupStatus.lastBackupLabel(lastBackupAt), '上次备份：2026-12-08 18:30');
  });

  test('backup timestamp is formatted for display', () {
    expect(formatBackupTime(DateTime(2026, 1, 2, 3, 4)), '2026-01-02 03:04');
    expect(formatImportedAt('2026-07-29T10:43:00.000'), '2026-07-29 10:43');
    expect(formatImportedAt(''), '未知');
    expect(formatImportedAt('not-a-date'), 'not-a-date');
  });

  test('backup file name uses readable date and time', () {
    expect(
      buildBackupFileName(DateTime(2026, 12, 14, 18, 30, 45)),
      '我想赚钱备份_2026-12-14_183045.json',
    );
  });
}
