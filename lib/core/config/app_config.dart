import 'package:flutter/foundation.dart';

class AppConfig {
  /// 自建服务地址，可用 `--dart-define=API_BASE_URL=...` 覆盖。
  ///
  /// 开发阶段默认连本机 Go 服务（先 `adb reverse tcp:8080 tcp:8080`），
  /// release 构建才连线上地址。
  static const _override = String.fromEnvironment('API_BASE_URL');

  static const apiBaseUrl = _override != ''
      ? _override
      : kReleaseMode
      ? 'https://pb.lrevan.top'
      : 'http://127.0.0.1:8080';
}
