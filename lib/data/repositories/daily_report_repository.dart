import 'package:drift/drift.dart';

import '../../core/database/database.dart';
import '../../core/format.dart';

class DailyReportRepository {
  DailyReportRepository(this._db);

  final AppDatabase _db;

  Future<List<DailyReport>> getAll() =>
      (_db.select(_db.dailyReports)
            ..orderBy([(t) => OrderingTerm.desc(t.date)]))
          .get();

  Stream<List<DailyReport>> watchAll() =>
      (_db.select(_db.dailyReports)
            ..orderBy([(t) => OrderingTerm.desc(t.date)]))
          .watch();

  Stream<DailyReport?> watchByDate(DateTime date) =>
      (_db.select(_db.dailyReports)
            ..where((t) => t.date.equals(dayOf(date))))
          .watchSingleOrNull();

  Future<DailyReport?> findByDate(DateTime date) =>
      (_db.select(_db.dailyReports)
            ..where((t) => t.date.equals(dayOf(date))))
          .getSingleOrNull();

  /// 标题必填；内容为空时存 null。
  Future<int> save({
    required DateTime date,
    required String title,
    String? content,
  }) async {
    final day = dayOf(date);
    final existing = await findByDate(day);
    final trimmedTitle = title.trim();
    final trimmedContent = content?.trim() ?? '';
    if (existing == null) {
      return _db.into(_db.dailyReports).insert(
        DailyReportsCompanion.insert(
          date: day,
          title: trimmedTitle,
          content: Value(trimmedContent.isEmpty ? null : trimmedContent),
        ),
      );
    }

    await (_db.update(_db.dailyReports)
          ..where((t) => t.id.equals(existing.id)))
        .write(
          DailyReportsCompanion(
            title: Value(trimmedTitle),
            content: Value(trimmedContent.isEmpty ? null : trimmedContent),
          ),
        );
    return existing.id;
  }

  Future<int> deleteById(int id) =>
      (_db.delete(_db.dailyReports)..where((t) => t.id.equals(id))).go();

  Future<int> deleteByDate(DateTime date) =>
      (_db.delete(_db.dailyReports)
            ..where((t) => t.date.equals(dayOf(date))))
          .go();

  Future<int> restore(DailyReport report) => _db.into(_db.dailyReports).insert(
    DailyReportsCompanion.insert(
      id: Value(report.id),
      date: report.date,
      title: report.title,
      content: Value(report.content),
      createdAt: Value(report.createdAt),
    ),
  );
}
