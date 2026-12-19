import 'package:drift/drift.dart';

import '../../core/database/database.dart';
import '../../core/format.dart';

class WorkLogSegmentInput {
  const WorkLogSegmentInput({
    this.startMinute,
    this.endMinute,
    this.autoMinutes = 0,
    required this.minutes,
  });

  final int? startMinute;
  final int? endMinute;
  final int autoMinutes;
  final int minutes;
}

class WorkLogRepository {
  WorkLogRepository(this._db);

  final AppDatabase _db;

  Future<List<WorkLog>> getByProject(int projectId) =>
      (_db.select(_db.workLogs)
            ..where((t) => t.projectId.equals(projectId))
            ..orderBy([(t) => OrderingTerm.asc(t.date), (t) => OrderingTerm.asc(t.id)]))
          .get();

  Stream<List<WorkLog>> watchAll() => _db.select(_db.workLogs).watch();

  Stream<List<WorkLog>> watchByDate(DateTime date) =>
      (_db.select(_db.workLogs)
            ..where((t) => t.date.equals(dayOf(date)))
            ..orderBy([(t) => OrderingTerm.asc(t.id)]))
          .watch();

  Stream<List<WorkLog>> watchByProject(int projectId) =>
      (_db.select(_db.workLogs)
            ..where((t) => t.projectId.equals(projectId))
            ..orderBy([
              (t) => OrderingTerm.desc(t.date),
              (t) => OrderingTerm.desc(t.id),
            ]))
          .watch();

  Future<WorkLog?> findById(int id) =>
      (_db.select(_db.workLogs)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<int> create({
    required int projectId,
    required DateTime date,
    required int minutes,
    String? note,
    String? attachmentPath,
    bool dingtalkSubmitted = false,
  }) => _db.into(_db.workLogs).insert(
    WorkLogsCompanion.insert(
      projectId: projectId,
      date: dayOf(date),
      minutes: minutes,
      note: Value(note),
      attachmentPath: Value(attachmentPath),
      dingtalkSubmitted: Value(dingtalkSubmitted),
    ),
  );

  /// 记录 + 时间段在同一个事务里写入，合计取各段最终时长之和。
  Future<int> createWithSegments({
    required int projectId,
    required DateTime date,
    required List<WorkLogSegmentInput> segments,
    String? note,
    String? attachmentPath,
    bool dingtalkSubmitted = false,
  }) {
    if (segments.isEmpty) {
      throw ArgumentError.value(segments, 'segments', '至少需要一段加班');
    }
    final total = segments.fold<int>(0, (sum, segment) => sum + segment.minutes);
    if (total <= 0) {
      throw ArgumentError('加班合计必须大于 0');
    }

    return _db.transaction(() async {
      final id = await _db.into(_db.workLogs).insert(
        WorkLogsCompanion.insert(
          projectId: projectId,
          date: dayOf(date),
          minutes: total,
          note: Value(note),
          attachmentPath: Value(attachmentPath),
          dingtalkSubmitted: Value(dingtalkSubmitted),
        ),
      );
      for (var index = 0; index < segments.length; index++) {
        final segment = segments[index];
        await _db.into(_db.workLogSegments).insert(
          WorkLogSegmentsCompanion.insert(
            workLogId: id,
            startMinute: Value(segment.startMinute),
            endMinute: Value(segment.endMinute),
            autoMinutes: Value(segment.autoMinutes),
            minutes: segment.minutes,
            sortOrder: Value(index),
          ),
        );
      }
      return id;
    });
  }

  /// 整条覆盖：更新日期、合计与备注，并用新时间段替换旧时间段（附件不动）。
  Future<void> updateWithSegments({
    required int workLogId,
    required DateTime date,
    required List<WorkLogSegmentInput> segments,
    String? note,
  }) {
    if (segments.isEmpty) {
      throw ArgumentError.value(segments, 'segments', '至少需要一段加班');
    }
    final total = segments.fold<int>(0, (sum, segment) => sum + segment.minutes);
    if (total <= 0) {
      throw ArgumentError('加班合计必须大于 0');
    }

    return _db.transaction(() async {
      await (_db.update(_db.workLogs)..where((t) => t.id.equals(workLogId)))
          .write(
            WorkLogsCompanion(
              date: Value(dayOf(date)),
              minutes: Value(total),
              note: Value(note),
            ),
          );
      await (_db.delete(_db.workLogSegments)
            ..where((t) => t.workLogId.equals(workLogId)))
          .go();
      for (var index = 0; index < segments.length; index++) {
        final segment = segments[index];
        await _db.into(_db.workLogSegments).insert(
          WorkLogSegmentsCompanion.insert(
            workLogId: workLogId,
            startMinute: Value(segment.startMinute),
            endMinute: Value(segment.endMinute),
            autoMinutes: Value(segment.autoMinutes),
            minutes: segment.minutes,
            sortOrder: Value(index),
          ),
        );
      }
    });
  }

  Future<List<WorkLogSegment>> getSegments(int workLogId) =>
      (_db.select(_db.workLogSegments)
            ..where((t) => t.workLogId.equals(workLogId))
            ..orderBy([
              (t) => OrderingTerm.asc(t.sortOrder),
              (t) => OrderingTerm.asc(t.id),
            ]))
          .get();

  Stream<List<WorkLogSegment>> watchAllSegments() =>
      (_db.select(_db.workLogSegments)
            ..orderBy([
              (t) => OrderingTerm.asc(t.workLogId),
              (t) => OrderingTerm.asc(t.sortOrder),
              (t) => OrderingTerm.asc(t.id),
            ]))
          .watch();

  Stream<List<WorkLogSegment>> watchSegments(int workLogId) =>
      (_db.select(_db.workLogSegments)
            ..where((t) => t.workLogId.equals(workLogId))
            ..orderBy([
              (t) => OrderingTerm.asc(t.sortOrder),
              (t) => OrderingTerm.asc(t.id),
            ]))
          .watch();

  Future<bool> setDingtalkSubmitted(int id, bool submitted) async {
    final updated = await (_db.update(_db.workLogs)
          ..where((t) => t.id.equals(id)))
        .write(WorkLogsCompanion(dingtalkSubmitted: Value(submitted)));
    return updated > 0;
  }

  Future<bool> update(WorkLog workLog) =>
      _db.update(_db.workLogs).replace(workLog);

  Future<int> delete(int id) =>
      (_db.delete(_db.workLogs)..where((t) => t.id.equals(id))).go();
}
