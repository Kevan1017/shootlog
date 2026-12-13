import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/core/database/enums.dart';
import 'package:shootlog/data/repositories/project_repository.dart';

/// 手动生成一份可直接「恢复备份 → 本地 zip」导入的假数据。
///
/// 平时 `flutter test` 会自动跳过；需要生成时：
/// ```bash
/// FAKE_BACKUP_OUT="D:/dev/shootlog/dist/fake-data" \
///   flutter test test/tools/generate_fake_backup_test.dart
/// ```
void main() {
  final outDir = Platform.environment['FAKE_BACKUP_OUT'];

  test(
    '生成假数据备份',
    () async {
      final dir = Directory(outDir!);
      dir.createSync(recursive: true);

      final dbFile = File('${dir.path}/shootlog.sqlite');
      for (final suffix in ['', '-wal', '-shm']) {
        final file = File('${dbFile.path}$suffix');
        if (file.existsSync()) file.deleteSync();
      }

      final db = AppDatabase(NativeDatabase(dbFile));
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final rng = Random(20261213);

      DateTime daysAgo(int days) => today.subtract(Duration(days: days));
      DateTime daysLater(int days) => today.add(Duration(days: days));

      final spaces = await db.select(db.spaces).get();
      final workSpace = spaces.firstWhere((s) => s.kind == SpaceKind.work);

      final weddingSpaceId = await db.into(db.spaces).insert(
        SpacesCompanion.insert(
          name: '婚礼跟拍',
          color: '#0F766E',
          kind: const Value(SpaceKind.work),
          sortOrder: const Value(2),
        ),
      );
      final adSpaceId = await db.into(db.spaces).insert(
        SpacesCompanion.insert(
          name: '广告短片',
          color: '#7C3AED',
          kind: const Value(SpaceKind.work),
          sortOrder: const Value(3),
        ),
      );
      final mediaSpaceId = await db.into(db.spaces).insert(
        SpacesCompanion.insert(
          name: '自媒体',
          color: '#0891B2',
          kind: const Value(SpaceKind.personal),
          sortOrder: const Value(4),
        ),
      );

      final projects = ProjectRepository(db);
      final huamaoId = await projects.create(
        name: '华茂家居新品短片',
        spaceId: workSpace.id,
        clientName: '华茂家居',
        startDate: daysAgo(40),
        endDate: daysLater(5),
        location: '上海 · 华茂展厅',
        contractAmount: 12000000,
      );
      final xingyeId = await projects.create(
        name: '星野咖啡品牌片',
        spaceId: workSpace.id,
        clientName: '星野咖啡',
        startDate: daysAgo(90),
        endDate: daysAgo(23),
        location: '杭州',
        contractAmount: 6800000,
        status: ProjectStatus.completed,
      );
      final linWeddingId = await projects.create(
        name: '林先生婚礼跟拍',
        spaceId: weddingSpaceId,
        clientName: '林先生',
        startDate: daysAgo(7),
        endDate: daysAgo(7),
        location: '苏州 · 金鸡湖酒店',
        contractAmount: 880000,
        status: ProjectStatus.completed,
      );
      final mediaId = await projects.create(
        name: '抖音账号短视频',
        spaceId: mediaSpaceId,
        clientName: '自营',
        startDate: daysAgo(120),
        contractAmount: 6000000,
      );
      final chenWeddingId = await projects.create(
        name: '陈女士婚礼跟拍',
        spaceId: weddingSpaceId,
        clientName: '陈女士',
        startDate: daysLater(7),
        endDate: daysLater(7),
        location: '无锡 · 太湖饭店',
        contractAmount: 960000,
      );
      final nightRunId = await projects.create(
        name: '城市夜跑纪录短片',
        spaceId: adSpaceId,
        clientName: '轻驰运动',
        startDate: daysAgo(28),
        endDate: daysAgo(3),
        location: '成都',
        contractAmount: 4500000,
        status: ProjectStatus.archived,
      );
      final annualId = await projects.create(
        name: '恒信科技年会快剪',
        spaceId: adSpaceId,
        clientName: '恒信科技',
        startDate: daysLater(15),
        endDate: daysLater(16),
        location: '南京',
        contractAmount: 3000000,
      );

      final logNotes = [
        '外景拍摄',
        '棚拍产品特写',
        '剪辑初稿',
        '客户沟通改片',
        '补拍空镜',
        '整理素材与备份',
        '婚礼全天跟拍',
        '调色与混音',
        '脚本分镜',
        '现场收音测试',
      ];
      var logCount = 0;
      for (var i = 0; i < 100; i++) {
        if (rng.nextDouble() < 0.45) continue;
        final date = daysAgo(i);
        final projectId = switch (i) {
          <= 7 => rng.nextBool() ? linWeddingId : mediaId,
          <= 28 => rng.nextBool() ? huamaoId : nightRunId,
          _ => [
            huamaoId,
            xingyeId,
            mediaId,
            huamaoId,
          ][rng.nextInt(4)],
        };
        final note = logNotes[rng.nextInt(logNotes.length)];

        if (i % 4 == 0) {
          final evening = 60 + rng.nextInt(4) * 30;
          final logId = await db.into(db.workLogs).insert(
            WorkLogsCompanion.insert(
              projectId: projectId,
              date: date,
              minutes: 480 + evening,
              note: Value(note),
              createdAt: Value(date.add(const Duration(hours: 22))),
            ),
          );
          await db.batch((batch) {
            batch.insertAll(db.workLogSegments, [
              WorkLogSegmentsCompanion.insert(
                workLogId: logId,
                startMinute: const Value(480),
                endMinute: const Value(720),
                autoMinutes: const Value(240),
                minutes: 240,
                sortOrder: const Value(0),
              ),
              WorkLogSegmentsCompanion.insert(
                workLogId: logId,
                startMinute: const Value(840),
                endMinute: const Value(1080),
                autoMinutes: const Value(240),
                minutes: 240,
                sortOrder: const Value(1),
              ),
              WorkLogSegmentsCompanion.insert(
                workLogId: logId,
                startMinute: const Value(1140),
                endMinute: Value(1140 + evening),
                autoMinutes: Value(evening),
                minutes: evening,
                sortOrder: const Value(2),
              ),
            ]);
          });
        } else {
          await db.into(db.workLogs).insert(
            WorkLogsCompanion.insert(
              projectId: projectId,
              date: date,
              minutes: 180 + rng.nextInt(10) * 45,
              note: Value(note),
              createdAt: Value(date.add(const Duration(hours: 22))),
            ),
          );
        }
        logCount++;
      }

      const reportTitles = [
        '华茂新品外景',
        '补拍产品特写与空镜',
        '星野咖啡剪辑初稿',
        '婚礼全天跟拍',
        '夜跑短片调色',
        '素材整理与备份',
        '客户看片会',
        '年会快剪踩点',
        '脚本分镜讨论',
        '补拍转场镜头',
        '收音返工',
        '抖音商单拍摄',
        '灯光测试',
        '剪辑二版交付',
        '外景转场补拍',
        '采访录制',
        '器材保养',
        '空镜与特写补拍',
      ];
      const reportSentences = [
        '上午外景，下午补拍产品特写三个镜头，收音临时改用无线麦。',
        '现场监听正常，回听还有一点底噪，明天补录一段。',
        '补拍转场两条，光线比上周稳定，客户对节奏满意。',
        '剪辑初稿过了一遍，重点调整了开头三秒和结尾字幕。',
        '婚礼全天跟拍，从早上接亲到晚上敬酒，电池带了六块刚好够。',
        '夜跑片子调色偏冷，路灯下肤色需要单独抠一下。',
        '素材拷了两份，一份放移动硬盘，一份留在电脑。',
        '客户临时加了一个产品俯拍镜头，补拍半小时收工。',
        '把上周的采访录音重新对了一遍时间线。',
        '下午和客户过脚本，砍掉两个复杂的转场，改成硬切。',
        '拍了两组空镜，窗边那组逆光效果不错。',
        '设备清单核对完毕，明天婚礼多带一支长焦。',
        '处理了收音的电流声，换了根线后正常。',
        '导出二版给客户，等反馈再定终版。',
        '把素材按场景重新命名，方便后期找镜头。',
      ];
      var reportCount = 0;
      for (var i = 0; i < 100; i++) {
        final date = daysAgo(i);
        if (date.weekday == DateTime.sunday && rng.nextDouble() < 0.6) {
          continue;
        }
        if (rng.nextDouble() < 0.22) continue;
        final title = reportTitles[rng.nextInt(reportTitles.length)];
        final content = rng.nextDouble() < 0.1
            ? null
            : '${reportSentences[rng.nextInt(reportSentences.length)]}'
                  '${reportSentences[rng.nextInt(reportSentences.length)]}';
        await db.into(db.dailyReports).insert(
          DailyReportsCompanion.insert(
            date: date,
            title: title,
            content: Value(content),
            createdAt: Value(date.add(const Duration(hours: 22))),
          ),
        );
        reportCount++;
      }

      Future<void> addIncome({
        required int projectId,
        required DateTime date,
        required int yuan,
        String? event,
        String? note,
        bool received = false,
        DateTime? receivedDate,
      }) => db.into(db.incomeRecords).insert(
        IncomeRecordsCompanion.insert(
          projectId: projectId,
          date: date,
          amount: yuan * 100,
          received: Value(received),
          receivedDate: Value(receivedDate),
          event: Value(event),
          note: Value(note),
        ),
      );

      await addIncome(
        projectId: huamaoId,
        date: daysAgo(38),
        yuan: 36000,
        event: '合同定金',
        note: '签约当天到账',
        received: true,
        receivedDate: daysAgo(37),
      );
      await addIncome(
        projectId: huamaoId,
        date: daysAgo(15),
        yuan: 30000,
        event: '拍摄中期款',
        received: true,
        receivedDate: daysAgo(15),
      );
      await addIncome(
        projectId: huamaoId,
        date: daysAgo(2),
        yuan: 54000,
        event: '尾款',
        note: '交付成片后结清',
      );
      await addIncome(
        projectId: xingyeId,
        date: daysAgo(85),
        yuan: 40000,
        event: '首款',
        received: true,
        receivedDate: daysAgo(84),
      );
      await addIncome(
        projectId: xingyeId,
        date: daysAgo(24),
        yuan: 28000,
        event: '尾款',
        received: true,
        receivedDate: daysAgo(23),
      );
      await addIncome(
        projectId: linWeddingId,
        date: daysAgo(30),
        yuan: 4800,
        event: '定金',
        received: true,
        receivedDate: daysAgo(30),
      );
      await addIncome(
        projectId: linWeddingId,
        date: daysAgo(7),
        yuan: 4000,
        event: '尾款',
        note: '当天现场结清',
        received: true,
        receivedDate: daysAgo(7),
      );
      await addIncome(
        projectId: mediaId,
        date: daysAgo(60),
        yuan: 1200,
        event: '平台分成',
        received: true,
        receivedDate: daysAgo(58),
      );
      await addIncome(
        projectId: mediaId,
        date: daysAgo(30),
        yuan: 5000,
        event: '品牌商单',
        note: '两条口播视频',
        received: true,
        receivedDate: daysAgo(28),
      );
      await addIncome(
        projectId: mediaId,
        date: daysAgo(10),
        yuan: 3500,
        event: '商单尾款',
        note: '等对方走流程',
      );
      await addIncome(
        projectId: chenWeddingId,
        date: daysAgo(2),
        yuan: 4800,
        event: '婚礼定金',
        note: '尾款当天结',
      );
      await addIncome(
        projectId: nightRunId,
        date: daysAgo(4),
        yuan: 45000,
        event: '全款',
        received: true,
        receivedDate: daysAgo(3),
      );
      await addIncome(
        projectId: annualId,
        date: daysAgo(1),
        yuan: 9000,
        event: '年会定金',
      );

      Future<void> addTodo({
        required String title,
        required DateTime due,
        int? projectId,
        bool done = false,
        DateTime? doneAt,
      }) => db.into(db.todos).insert(
        TodosCompanion.insert(
          title: title,
          dueDate: due,
          projectId: Value(projectId),
          done: Value(done),
          doneAt: Value(doneAt),
        ),
      );

      await addTodo(
        title: '交华茂二版剪辑',
        due: daysAgo(3).add(const Duration(hours: 18)),
        projectId: huamaoId,
      );
      await addTodo(
        title: '确认婚礼当天流程',
        due: daysAgo(5).add(const Duration(hours: 20)),
        projectId: linWeddingId,
        done: true,
        doneAt: daysAgo(5).add(const Duration(hours: 19, minutes: 30)),
      );
      await addTodo(
        title: '导出星野咖啡成片',
        due: today.add(const Duration(hours: 20)),
        projectId: xingyeId,
      );
      await addTodo(
        title: '给林先生发精修链接',
        due: today.add(const Duration(hours: 21, minutes: 30)),
        projectId: linWeddingId,
      );
      await addTodo(
        title: '备份手机素材',
        due: daysLater(1).add(const Duration(hours: 9, minutes: 30)),
      );
      await addTodo(
        title: '交抖音商单初稿',
        due: daysLater(2).add(const Duration(hours: 18)),
        projectId: mediaId,
      );
      await addTodo(
        title: '陈女士婚礼设备清单',
        due: daysLater(5).add(const Duration(hours: 10)),
        projectId: chenWeddingId,
      );
      await addTodo(
        title: '年会快剪脚本',
        due: daysLater(7).add(const Duration(hours: 15)),
        projectId: annualId,
      );
      await addTodo(
        title: '续费云盘',
        due: daysLater(9).add(const Duration(hours: 12)),
      );
      await addTodo(
        title: '补拍华茂产品特写',
        due: daysAgo(1).add(const Duration(hours: 19)),
        projectId: huamaoId,
        done: true,
        doneAt: daysAgo(1).add(const Duration(hours: 22, minutes: 10)),
      );

      await db.customStatement('PRAGMA wal_checkpoint(TRUNCATE)');
      final version = (await db
              .customSelect('PRAGMA user_version')
              .getSingle())
          .data
          .values
          .first;
      expect(version, db.schemaVersion);
      await db.close();
      for (final suffix in ['-wal', '-shm']) {
        final file = File('${dbFile.path}$suffix');
        if (file.existsSync()) file.deleteSync();
      }

      final dbBytes = dbFile.readAsBytesSync();
      final metaBytes = utf8.encode(
        jsonEncode({
          'schemaVersion': db.schemaVersion,
          'appVersion': '1.0.0-fake',
          'createdAt': DateTime.now().toIso8601String(),
        }),
      );
      final archive = Archive()
        ..addFile(
          ArchiveFile('shootlog.sqlite', dbBytes.length, dbBytes),
        )
        ..addFile(ArchiveFile('meta.json', metaBytes.length, metaBytes));
      final zipFile = File('${dir.path}/shootlog-fake.zip');
      zipFile.writeAsBytesSync(ZipEncoder().encode(archive), flush: true);

      // 只保留 zip，避免误把裸库当备份传出去。
      dbFile.deleteSync();

      // ignore: avoid_print
      print(
        '已生成 ${zipFile.path}\n'
        '日报 $reportCount 条 · 工时 $logCount 条 · 收入 13 条 · 待办 10 条 · 空间 5 个 · 项目 7 个',
      );
    },
    skip: outDir == null
        ? '仅手动生成：FAKE_BACKUP_OUT=<输出目录> flutter test test/tools/generate_fake_backup_test.dart'
        : false,
  );
}
