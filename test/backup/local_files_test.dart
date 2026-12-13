import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/features/backup/local_files.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('top.lrevan.shootlog/storage');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('原生通道可用时直接写入拾光文件夹，不弹保存框', () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'listLocalBackups') return <Object?>[];
      return '/storage/emulated/0/拾光/shootlog-20261213-090000.zip';
    });

    final saved = await const SystemLocalFileAccess().save(
      filename: 'shootlog-20261213-090000.zip',
      bytes: [1, 2, 3],
    );

    expect(saved, isTrue);
    final saveCall = calls.firstWhere((call) => call.method == 'saveToFolder');
    final args = saveCall.arguments as Map;
    expect(args['filename'], 'shootlog-20261213-090000.zip');
    expect(args['bytes'], Uint8List.fromList([1, 2, 3]));
  });

  test('未开启所有文件访问权限时抛 StoragePermissionRequired', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'need_permission');
    });

    expect(
      const SystemLocalFileAccess().save(filename: 'a.zip', bytes: [1]),
      throwsA(isA<StoragePermissionRequired>()),
    );
  });

  test('原生返回 null（Android 10 及以下）时回退到系统保存框', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => null);

    // 单测环境没有 file_picker 插件，回退调用会抛插件未实现异常。
    expect(
      const SystemLocalFileAccess().save(filename: 'a.zip', bytes: [1]),
      throwsA(anyOf(isA<UnimplementedError>(), isA<MissingPluginException>())),
    );
  });

  test('列出拾光备份并按时间从新到旧排序', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'listLocalBackups');
      return <Object?>[
        {'name': 'shootlog-a.zip', 'size': 1024, 'modified': 1000},
        {
          'name': 'pre-restore-shootlog-b.zip',
          'size': 2048,
          'modified': 3000,
        },
        {'name': 'shootlog-c.zip', 'size': 512},
      ];
    });

    final items = await const SystemLocalFileAccess().listBackups();

    expect(items.map((item) => item.name), [
      'pre-restore-shootlog-b.zip',
      'shootlog-a.zip',
      'shootlog-c.zip',
    ]);
    expect(items.first.size, 2048);
    expect(
      items.first.modified,
      DateTime.fromMillisecondsSinceEpoch(3000),
    );
    expect(items.last.modified, isNull);
  });

  test('未授权时查看列表抛 StoragePermissionRequired', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'need_permission');
    });

    expect(
      const SystemLocalFileAccess().listBackups(),
      throwsA(isA<StoragePermissionRequired>()),
    );
  });

  test('删除备份把文件名交给原生', () async {
    MethodCall? captured;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      captured = call;
      return true;
    });

    await const SystemLocalFileAccess().deleteBackup('shootlog-a.zip');

    expect(captured?.method, 'deleteLocalBackup');
    expect((captured?.arguments as Map)['name'], 'shootlog-a.zip');
  });
}
