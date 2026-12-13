import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../core/database/database.dart';

/// 对全部业务表做内容摘要，用来判断「数据有没有变化」。
///
/// 不只看行数和最大 id：修改标题、勾选待办这类更新也要能识别出来，
/// 所以按表逐行读取后统一做 SHA-256。单人使用的数据量下开销可以忽略。
class AutoBackupFingerprint {
  AutoBackupFingerprint(this._db);

  static const tables = [
    'spaces',
    'projects',
    'work_logs',
    'work_log_segments',
    'income_records',
    'daily_reports',
    'todos',
  ];

  final AppDatabase _db;

  Future<String> compute() async {
    final buffer = StringBuffer();
    for (final table in tables) {
      final rows = await _db
          .customSelect('SELECT * FROM $table ORDER BY id')
          .get();
      buffer
        ..write(table)
        ..write(':')
        ..write(rows.length)
        ..write('\n');
      for (final row in rows) {
        buffer.write(
          row.data.values.map((value) => value ?? '').join('\u0001'),
        );
        buffer.write('\n');
      }
    }
    return sha256.convert(utf8.encode(buffer.toString())).toString();
  }
}
