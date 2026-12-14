import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/export_service.dart';

/// 最近一次成功导出的时间；没有备份过时为 null。
final lastBackupAtProvider = FutureProvider<DateTime?>((ref) {
  return ExportService().getLastBackupAt();
});
