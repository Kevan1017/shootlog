import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';

class PickedLocalBackup {
  const PickedLocalBackup({required this.name, required this.bytes});

  final String name;
  final List<int> bytes;
}

class LocalBackupFile {
  const LocalBackupFile({
    required this.name,
    required this.size,
    required this.modified,
  });

  final String name;
  final int size;
  final DateTime? modified;
}

/// 手机存储权限（MANAGE_EXTERNAL_STORAGE）未开启，页面需要引导用户去设置。
class StoragePermissionRequired implements Exception {
  const StoragePermissionRequired();
}

/// 系统文件对话框的薄封装，测试里可替换为假实现。
abstract class LocalFileAccess {
  /// 保存 zip 到手机内部存储的「拾光」文件夹；返回是否成功。
  /// 未授权时抛 [StoragePermissionRequired]。
  Future<bool> save({required String filename, required List<int> bytes});

  /// 是否具备直接写入「拾光」文件夹的条件（Android 11+ 且已授权）。
  Future<bool> hasFolderAccess();

  /// 静默保存每日快照；不弹系统保存框，不具备条件或失败时返回 false。
  Future<bool> saveSnapshot({
    required String filename,
    required List<int> bytes,
  });

  /// 打开系统的「所有文件访问权限」设置页。
  Future<void> openStorageSettings();

  /// 选择一份本地 zip；用户取消返回 null。
  Future<PickedLocalBackup?> pickZip();

  /// 列出「拾光」文件夹里的备份，按时间从新到旧。
  Future<List<LocalBackupFile>> listBackups();

  /// 删除「拾光」文件夹里的一份备份；未授权时抛 [StoragePermissionRequired]。
  Future<void> deleteBackup(String name);
}

class SystemLocalFileAccess implements LocalFileAccess {
  const SystemLocalFileAccess([
    this._channel = const MethodChannel('top.lrevan.shootlog/storage'),
  ]);

  /// 本地手动备份最多保留 5 份，恢复前的留底最多保留 3 份。
  static const keepManualLocal = 5;
  static const keepPreRestoreLocal = 3;

  final MethodChannel _channel;

  @override
  Future<bool> save({
    required String filename,
    required List<int> bytes,
  }) async {
    if (await _saveToFolder(filename, bytes)) {
      await _pruneLocal();
      return true;
    }
    final uri = await FilePicker.saveFile(
      dialogTitle: '保存备份到手机',
      fileName: filename,
      mimeType: 'application/zip',
      bytes: Uint8List.fromList(bytes),
    );
    if (uri != null) await _pruneLocal();
    return uri != null;
  }

  @override
  Future<bool> hasFolderAccess() async {
    try {
      return await _channel.invokeMethod<bool>('hasFolderAccess') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<bool> saveSnapshot({
    required String filename,
    required List<int> bytes,
  }) async {
    try {
      return await _saveToFolder(filename, bytes);
    } catch (_) {
      return false;
    }
  }

  /// 原生直接写入内部存储「拾光」文件夹；
  /// 通道不存在（非 Android / 单测）或 Android 10 及以下返回 null 时走保存框。
  Future<bool> _saveToFolder(String filename, List<int> bytes) async {
    try {
      final path = await _channel.invokeMethod<String>('saveToFolder', {
        'filename': filename,
        'bytes': Uint8List.fromList(bytes),
      });
      return path != null;
    } on PlatformException catch (e) {
      if (e.code == 'need_permission') throw const StoragePermissionRequired();
      rethrow;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<void> openStorageSettings() async {
    try {
      await _channel.invokeMethod<void>('openStorageSettings');
    } on MissingPluginException {
      // 桌面或测试环境没有该通道，忽略。
    }
  }

  @override
  Future<PickedLocalBackup?> pickZip() async {
    final file = await FilePicker.pickFile(
      dialogTitle: '选择备份文件',
      type: FileType.custom,
      allowedExtensions: const ['zip'],
    );
    if (file == null) return null;
    return PickedLocalBackup(name: file.name, bytes: await file.readAsBytes());
  }

  @override
  Future<List<LocalBackupFile>> listBackups() async {
    final List<Object?>? raw;
    try {
      raw = await _channel.invokeListMethod<Object?>('listLocalBackups');
    } on PlatformException catch (e) {
      if (e.code == 'need_permission') throw const StoragePermissionRequired();
      rethrow;
    } on MissingPluginException {
      return const [];
    }
    final items = <LocalBackupFile>[];
    for (final entry in raw ?? const <Object?>[]) {
      if (entry is! Map) continue;
      final name = entry['name'];
      if (name is! String || name.isEmpty) continue;
      final size = entry['size'];
      final modified = entry['modified'];
      items.add(
        LocalBackupFile(
          name: name,
          size: size is int ? size : 0,
          modified: modified is int
              ? DateTime.fromMillisecondsSinceEpoch(modified)
              : null,
        ),
      );
    }
    items.sort((a, b) {
      final left = a.modified ?? DateTime.fromMillisecondsSinceEpoch(0);
      final right = b.modified ?? DateTime.fromMillisecondsSinceEpoch(0);
      final byTime = right.compareTo(left);
      return byTime != 0 ? byTime : b.name.compareTo(a.name);
    });
    return items;
  }

  @override
  Future<void> deleteBackup(String name) async {
    await _channel.invokeMethod<bool>('deleteLocalBackup', {'name': name});
  }

  /// 只清理超出保留份数的旧备份，失败不影响本次保存结果。
  Future<void> _pruneLocal() async {
    try {
      final files = await listBackups();
      final manuals =
          files.where((file) => file.name.startsWith('shootlog-')).toList();
      final preRestores =
          files.where((file) => file.name.startsWith('pre-restore-')).toList();
      final stale = [
        ...manuals.skip(keepManualLocal),
        ...preRestores.skip(keepPreRestoreLocal),
      ];
      for (final file in stale) {
        try {
          await deleteBackup(file.name);
        } catch (_) {
          // 单份删除失败下次再清。
        }
      }
    } catch (_) {
      // 列表拉取失败下次再清。
    }
  }
}
