import 'package:drift/drift.dart';

import '../../core/database/database.dart';
import '../../core/format.dart';

class IncomeRecordRepository {
  IncomeRecordRepository(this._db);

  final AppDatabase _db;

  Stream<List<IncomeRecord>> watchByProject(int projectId) =>
      (_db.select(_db.incomeRecords)
            ..where((t) => t.projectId.equals(projectId))
            ..orderBy([
              (t) => OrderingTerm.desc(t.date),
              (t) => OrderingTerm.desc(t.id),
            ]))
          .watch();

  Stream<List<IncomeRecord>> watchAll() =>
      (_db.select(_db.incomeRecords)..orderBy([
            (t) => OrderingTerm.desc(t.date),
            (t) => OrderingTerm.desc(t.id),
          ]))
          .watch();

  Future<IncomeRecord?> findById(int id) =>
      (_db.select(_db.incomeRecords)..where((t) => t.id.equals(id)))
          .getSingleOrNull();

  Future<int> create({
    required int projectId,
    required DateTime date,
    required int amount,
    String? event,
    String? note,
  }) => _db.into(_db.incomeRecords).insert(
    IncomeRecordsCompanion.insert(
      projectId: projectId,
      date: dayOf(date),
      amount: amount,
      event: Value(event),
      note: Value(note),
    ),
  );

  Future<bool> update(IncomeRecord record) =>
      _db.update(_db.incomeRecords).replace(record);

  Future<void> markReceived(int id, DateTime receivedDate) =>
      (_db.update(_db.incomeRecords)..where((t) => t.id.equals(id))).write(
        IncomeRecordsCompanion(
          received: const Value(true),
          receivedDate: Value(dayOf(receivedDate)),
        ),
      );

  Future<int> delete(int id) =>
      (_db.delete(_db.incomeRecords)..where((t) => t.id.equals(id))).go();
}
