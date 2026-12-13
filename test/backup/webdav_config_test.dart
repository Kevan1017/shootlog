import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/features/backup/webdav_config.dart';

void main() {
  WebDavConfig config(String baseUrl) => WebDavConfig(
    baseUrl: baseUrl,
    username: 'k@example.com',
    password: 'app-pass',
  );

  test('默认根目录自动落到 shootlog 子目录', () {
    expect(
      config(WebDavConfig.defaultBaseUrl).backupFolderUrl,
      'https://dav.jianguoyun.com/dav/shootlog/',
    );
  });

  test('已经填到 shootlog 目录时不重复嵌套', () {
    expect(
      config('https://dav.jianguoyun.com/dav/shootlog/').backupFolderUrl,
      'https://dav.jianguoyun.com/dav/shootlog/',
    );
  });

  test('自定义目录下同样建 shootlog 子目录', () {
    expect(
      config('https://dav.example.test/dav/ceshi').backupFolderUrl,
      'https://dav.example.test/dav/ceshi/shootlog/',
    );
  });

  test('云盘开关默认开启，关闭后规范化仍保留', () {
    expect(config(WebDavConfig.defaultBaseUrl).enabled, isTrue);

    final disabled = config(WebDavConfig.defaultBaseUrl).withEnabled(false);

    expect(disabled.enabled, isFalse);
    expect(disabled.normalized().enabled, isFalse);
    expect(
      disabled.normalized().backupFolderUrl,
      'https://dav.jianguoyun.com/dav/shootlog/',
    );
  });
}
