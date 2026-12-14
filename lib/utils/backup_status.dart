/// 备份状态判断与时间展示。
class BackupStatus {
  BackupStatus._();

  /// 超过这个时间未备份就提醒用户。
  static const Duration reminderInterval = Duration(days: 7);

  static bool needsBackup(DateTime? lastBackupAt, {DateTime? now}) {
    if (lastBackupAt == null) return true;
    final current = now ?? DateTime.now();
    return current.difference(lastBackupAt) >= reminderInterval;
  }

  static String lastBackupLabel(DateTime? lastBackupAt) {
    if (lastBackupAt == null) return '还没有备份过';
    return '上次备份：${formatBackupTime(lastBackupAt)}';
  }
}

String formatBackupTime(DateTime time) {
  final local = time.toLocal();
  final month = local.month.toString().padLeft(2, '0');
  final day = local.day.toString().padLeft(2, '0');
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '${local.year}-$month-$day $hour:$minute';
}

/// 生成便于识别的备份文件名，例如：
/// `我想赚钱备份_2026-12-14_183045.json`
String buildBackupFileName(DateTime time) {
  final local = time.toLocal();
  final month = local.month.toString().padLeft(2, '0');
  final day = local.day.toString().padLeft(2, '0');
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  final second = local.second.toString().padLeft(2, '0');
  return '我想赚钱备份_${local.year}-$month-$day'
      '_$hour$minute$second.json';
}

/// 把备份 JSON 里的 ISO 时间转成易读文本。
String formatImportedAt(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '未知';
  final parsed = DateTime.tryParse(trimmed);
  if (parsed == null) return trimmed;
  return formatBackupTime(parsed);
}
