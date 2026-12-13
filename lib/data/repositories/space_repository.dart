import 'package:drift/drift.dart';

import '../../core/database/database.dart';
import '../../core/database/enums.dart';

class SpaceRepository {
  SpaceRepository(this._db);

  final AppDatabase _db;

  Future<List<Space>> getAll() => _ordered().get();

  Stream<List<Space>> watchAll() => _ordered().watch();

  Stream<Space?> watchById(int id) =>
      (_db.select(_db.spaces)..where((t) => t.id.equals(id)))
          .watchSingleOrNull();

  SimpleSelectStatement<$SpacesTable, Space> _ordered() =>
      _db.select(_db.spaces)
        ..orderBy([
          (t) => OrderingTerm.asc(t.sortOrder),
          (t) => OrderingTerm.asc(t.id),
        ]);

  Future<int> create({
    required String name,
    required String color,
    required SpaceKind kind,
    int sortOrder = 0,
  }) => _db.into(_db.spaces).insert(
    SpacesCompanion.insert(
      name: name,
      color: color,
      kind: Value(kind),
      sortOrder: Value(sortOrder),
    ),
  );

  Future<bool> updateKind(int id, SpaceKind kind) async {
    final updated = await (_db.update(_db.spaces)
          ..where((t) => t.id.equals(id)))
        .write(SpacesCompanion(kind: Value(kind)));
    return updated > 0;
  }

  Future<bool> rename(int id, String name) async {
    final updated = await (_db.update(_db.spaces)
          ..where((t) => t.id.equals(id)))
        .write(SpacesCompanion(name: Value(name)));
    return updated > 0;
  }

  Future<bool> updateColor(int id, String color) async {
    final updated = await (_db.update(_db.spaces)
          ..where((t) => t.id.equals(id)))
        .write(SpacesCompanion(color: Value(color)));
    return updated > 0;
  }

  Future<int> projectCount(int id) async {
    final count = _db.projects.id.count();
    final query = _db.selectOnly(_db.projects)
      ..addColumns([count])
      ..where(_db.projects.spaceId.equals(id));
    final row = await query.getSingle();
    return row.read(count) ?? 0;
  }

  /// 空间下仍有项目时不允许删除。
  Future<bool> delete(int id) async {
    if (await projectCount(id) > 0) return false;
    final deleted = await (_db.delete(_db.spaces)
          ..where((t) => t.id.equals(id)))
        .go();
    return deleted > 0;
  }
}
