import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/database/database.dart';

class DataOverview {
  const DataOverview({
    required this.databaseBytes,
    required this.reportCount,
    required this.projectCount,
    required this.workLogCount,
    required this.incomeCount,
    required this.todoCount,
    required this.unreceivedIncomeCents,
    required this.totalWorkMinutes,
    required this.activeProjectCount,
    this.lastBackupAt,
    this.lastRestoreAt,
  });

  final int? databaseBytes;
  final int reportCount;
  final int projectCount;
  final int workLogCount;
  final int incomeCount;
  final int todoCount;
  final int unreceivedIncomeCents;
  final int totalWorkMinutes;
  final int activeProjectCount;
  final DateTime? lastBackupAt;
  final DateTime? lastRestoreAt;
}

class DataOverviewService {
  DataOverviewService(this._db, {Future<Directory> Function()? documentsDir})
    : _documentsDir = documentsDir ?? getApplicationDocumentsDirectory;

  final AppDatabase _db;
  final Future<Directory> Function() _documentsDir;

  Future<DataOverview> load() async {
    final bytesFuture = _databaseBytes();
    final metrics = await Future.wait([
      _count('daily_reports'),
      _count('projects'),
      _count('work_logs'),
      _count('income_records'),
      _count('todos'),
      _sum('amount', 'income_records', 'received = 0'),
      _sum('minutes', 'work_logs'),
      _count('projects', "status = 'active'"),
    ]);
    return DataOverview(
      databaseBytes: await bytesFuture,
      reportCount: metrics[0],
      projectCount: metrics[1],
      workLogCount: metrics[2],
      incomeCount: metrics[3],
      todoCount: metrics[4],
      unreceivedIncomeCents: metrics[5],
      totalWorkMinutes: metrics[6],
      activeProjectCount: metrics[7],
    );
  }

  Future<int?> _databaseBytes() async {
    try {
      final dir = await _documentsDir();
      var total = 0;
      for (final suffix in ['', '-wal', '-shm']) {
        final file = File(p.join(dir.path, 'shootlog.sqlite$suffix'));
        if (await file.exists()) total += await file.length();
      }
      return total;
    } catch (_) {
      return null;
    }
  }

  Future<int> _count(String table, [String? where]) async {
    final suffix = where == null ? '' : ' WHERE $where';
    final row = await _db
        .customSelect('SELECT COUNT(*) AS c FROM $table$suffix')
        .getSingle();
    return row.read<int>('c');
  }

  Future<int> _sum(String column, String table, [String? where]) async {
    final suffix = where == null ? '' : ' WHERE $where';
    final row = await _db
        .customSelect(
          'SELECT COALESCE(SUM($column), 0) AS s FROM $table$suffix',
        )
        .getSingle();
    return row.read<int>('s');
  }
}
