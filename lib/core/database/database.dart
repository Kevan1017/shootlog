import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'converters.dart';
import 'enums.dart';

part 'database.g.dart';

class Spaces extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().unique()();

  /// 十六进制颜色，如 `#3B5BDB`。
  TextColumn get color => text()();

  /// 归属：work 或 personal。
  TextColumn get kind =>
      text().withDefault(const Constant('work')).map(const SpaceKindConverter())();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}

class Projects extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  IntColumn get spaceId =>
      integer().references(Spaces, #id, onDelete: KeyAction.restrict)();
  TextColumn get clientName => text().nullable()();
  DateTimeColumn get startDate => dateTime().nullable()();
  DateTimeColumn get endDate => dateTime().nullable()();
  TextColumn get location => text().nullable()();

  /// 单位：分。
  IntColumn get contractAmount => integer().nullable()();
  TextColumn get status =>
      text().withDefault(const Constant('active')).map(const ProjectStatusConverter())();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@TableIndex(name: 'work_logs_project_date', columns: {#projectId, #date})
class WorkLogs extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get projectId =>
      integer().references(Projects, #id, onDelete: KeyAction.cascade)();
  DateTimeColumn get date => dateTime()();

  /// 单位：分钟；等于各时间段最终时长之和。
  IntColumn get minutes => integer()();
  TextColumn get note => text().nullable()();
  TextColumn get attachmentPath => text().nullable()();

  /// 是否已在钉钉提交这条加班。
  BoolColumn get dingtalkSubmitted =>
      boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@TableIndex(name: 'work_log_segments_log', columns: {#workLogId})
class WorkLogSegments extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get workLogId =>
      integer().references(WorkLogs, #id, onDelete: KeyAction.cascade)();

  /// 当天分钟数（0–1439）；只填时长时为空。
  IntColumn get startMinute => integer().nullable()();
  IntColumn get endMinute => integer().nullable()();

  /// 按区间自动算出的分钟数；只填时长时为 0。
  IntColumn get autoMinutes => integer().withDefault(const Constant(0))();

  /// 最终计入加班的分钟数（可手改）。
  IntColumn get minutes => integer()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}

@TableIndex(name: 'income_records_project_date', columns: {#projectId, #date})
class IncomeRecords extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get projectId =>
      integer().references(Projects, #id, onDelete: KeyAction.cascade)();
  DateTimeColumn get date => dateTime()();

  /// 单位：分。
  IntColumn get amount => integer()();
  BoolColumn get received => boolean().withDefault(const Constant(false))();
  DateTimeColumn get receivedDate => dateTime().nullable()();
  TextColumn get event => text().nullable()();
  TextColumn get note => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class DailyReports extends Table {
  IntColumn get id => integer().autoIncrement()();
  DateTimeColumn get date => dateTime().unique()();
  TextColumn get title => text()();
  TextColumn get content => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class Todos extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  DateTimeColumn get dueDate => dateTime()();
  IntColumn get projectId => integer()
      .nullable()
      .references(Projects, #id, onDelete: KeyAction.setNull)();
  BoolColumn get done => boolean().withDefault(const Constant(false))();
  DateTimeColumn get doneAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@DriftDatabase(
  tables: [
    Spaces,
    Projects,
    WorkLogs,
    WorkLogSegments,
    IncomeRecords,
    DailyReports,
    Todos,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? driftDatabase(name: 'shootlog'));

  /// 从该版本起，后续已发布版本升级必须提供按顺序的增量迁移。
  static const int firstMigratableSchemaVersion = 13;

  @override
  int get schemaVersion => 14;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _seedDefaults();
    },
    onUpgrade: (m, from, to) async {
      var version = from;
      // 已发布版本之间的结构变化按版本顺序补迁移，保留正式版用户数据。
      if (version == 13) {
        await m.addColumn(workLogs, workLogs.dingtalkSubmitted);
        version = 14;
      }
      if (version == to) return;

      // 未覆盖的版本差异（开发中的库、降级等）仍整库重建。
      for (final table in [
        'todos',
        'daily_reports',
        'income_records',
        'work_log_segments',
        'work_logs',
        'projects',
        'spaces',
      ]) {
        await customStatement('DROP TABLE IF EXISTS $table');
      }
      await m.createAll();
      await _seedDefaults();
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  Future<void> _seedDefaults() async {
    await batch((batch) {
      batch.insertAll(spaces, [
        SpacesCompanion.insert(
          name: '公司项目',
          color: '#3B5BDB',
          kind: const Value(SpaceKind.work),
          sortOrder: const Value(0),
        ),
        SpacesCompanion.insert(
          name: '个人项目',
          color: '#B45309',
          kind: const Value(SpaceKind.personal),
          sortOrder: const Value(1),
        ),
      ]);
    });
  }
}
