import 'package:flutter/services.dart';

class UpdateInstallException implements Exception {
  const UpdateInstallException(this.code);

  final String code;

  @override
  String toString() => 'UpdateInstallException($code)';
}

abstract class UpdateInstaller {
  Future<int?> availableBytes(String path);

  Future<bool> canInstallApk();

  Future<bool> openInstallPermissionSettings();

  Future<void> installApk({
    required String path,
    required String expectedPackageName,
  });
}

class MethodChannelUpdateInstaller implements UpdateInstaller {
  const MethodChannelUpdateInstaller([
    this._channel = const MethodChannel('top.lrevan.shootlog/install'),
  ]);

  final MethodChannel _channel;

  @override
  Future<int?> availableBytes(String path) async {
    try {
      return await _channel.invokeMethod<int>('availableBytes', {'path': path});
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<bool> canInstallApk() async {
    try {
      return await _channel.invokeMethod<bool>('canInstallApk') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> openInstallPermissionSettings() async {
    try {
      return await _channel.invokeMethod<bool>(
            'openInstallPermissionSettings',
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> installApk({
    required String path,
    required String expectedPackageName,
  }) async {
    try {
      await _channel.invokeMethod<void>('installApk', {
        'path': path,
        'expectedPackageName': expectedPackageName,
      });
    } on PlatformException catch (e) {
      throw UpdateInstallException(e.code);
    } on MissingPluginException {
      throw const UpdateInstallException('no_installer');
    }
  }
}
