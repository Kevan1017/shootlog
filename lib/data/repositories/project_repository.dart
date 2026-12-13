import 'package:drift/drift.dart';

import '../../core/database/database.dart';
import '../../core/database/enums.dart';
import '../../core/format.dart';

class ProjectRepository {
  ProjectRepository(this._db);

  final AppDatabase _db;

  Future<List<Project>> getAll() => _db.select(_db.projects).get();

  Stream<List<Project>> watchAll() => _db.select(_db.projects).watch();

  Stream<Project?> watchById(int id) =>
      (_db.select(_db.projects)..where((t) => t.id.equals(id)))
          .watchSingleOrNull();

  Future<Project?> findById(int id) =>
      (_db.select(_db.projects)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<int> create({
    required String name,
    required int spaceId,
    String? clientName,
    int? contractAmount,
    DateTime? startDate,
    DateTime? endDate,
    String? location,
    ProjectStatus status = ProjectStatus.active,
  }) => _db.into(_db.projects).insert(
    ProjectsCompanion.insert(
      name: name,
      spaceId: spaceId,
      clientName: Value(clientName),
      contractAmount: Value(contractAmount),
      startDate: Value(startDate == null ? null : dayOf(startDate)),
      endDate: Value(endDate == null ? null : dayOf(endDate)),
      location: Value(location),
      status: Value(status),
    ),
  );

  Future<bool> update(Project project) =>
      _db.update(_db.projects).replace(project);

  Future<int> delete(int id) =>
      (_db.delete(_db.projects)..where((t) => t.id.equals(id))).go();
}
