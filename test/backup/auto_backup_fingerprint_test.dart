import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/features/backup/auto_backup_fingerprint.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase db;
  late AutoBackupFingerprint fingerprint;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    fingerprint = AutoBackupFingerprint(db);
  });

  tearDown(() => db.close());

  Future<void> addTodo(String title) => db
      .into(db.todos)
      .insert(TodosCompanion.insert(title: title, dueDate: DateTime(2026)));

  test('数据不变时指纹稳定', () async {
    final first = await fingerprint.compute();
    final second = await fingerprint.compute();

    expect(first, second);
  });

  test('新增记录改变指纹', () async {
    final before = await fingerprint.compute();
    await addTodo('写日报');
    final after = await fingerprint.compute();

    expect(after, isNot(before));
  });

  test('修改内容改变指纹（行数与最大 id 都不变）', () async {
    await addTodo('写日报');
    final before = await fingerprint.compute();

    await db.customStatement(
      "UPDATE todos SET title = '写周报' WHERE title = '写日报'",
    );
    final after = await fingerprint.compute();

    expect(after, isNot(before));
  });

  test('删除记录改变指纹', () async {
    await addTodo('写日报');
    final before = await fingerprint.compute();

    await db.customStatement('DELETE FROM todos');
    final after = await fingerprint.compute();

    expect(after, isNot(before));
  });
}
