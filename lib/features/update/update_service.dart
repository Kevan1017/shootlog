import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

/// 一次「可更新」的结果；[fetchLatest] 返回 null 表示检查失败，不代表已是最新。
class AppUpdate {
  const AppUpdate({
    required this.version,
    required this.notes,
    required this.downloadUrl,
    required this.sizeBytes,
    this.sha256,
  });

  /// 去掉 v 前缀的版本号，如 1.0.2。
  final String version;
  final String notes;
  final Uri downloadUrl;
  final int sizeBytes;

  /// 小写十六进制的 SHA-256；Release 未提供摘要时为 null。
  final String? sha256;

  String get sizeLabel {
    if (sizeBytes <= 0) return '';
    return '${(sizeBytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }
}

/// 只允许从 GitHub 的 HTTPS 域名下载安装包。
bool isTrustedDownloadUrl(Uri uri) {
  if (uri.scheme != 'https') return false;
  final host = uri.host.toLowerCase();
  return host == 'github.com' ||
      host == 'githubusercontent.com' ||
      host.endsWith('.githubusercontent.com');
}

abstract class UpdateApi {
  /// 网络失败、解析失败一律返回 null，由界面决定提示文案。
  Future<AppUpdate?> fetchLatest();
}

class GitHubUpdateApi implements UpdateApi {
  GitHubUpdateApi({http.Client? client, this.repo = 'Kevan1017/shootlog'})
    : _client = client ?? http.Client();

  final http.Client _client;
  final String repo;

  @override
  Future<AppUpdate?> fetchLatest() async {
    try {
      final response = await _client
          .get(
            Uri.parse('https://api.github.com/repos/$repo/releases/latest'),
            headers: const {'Accept': 'application/vnd.github+json'},
          )
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;

      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is! Map<String, dynamic>) return null;

      final tag = data['tag_name'];
      if (tag is! String || tag.isEmpty) return null;

      final assets = data['assets'];
      if (assets is! List) return null;
      Map<String, dynamic>? apk;
      for (final asset in assets) {
        if (asset is Map<String, dynamic> &&
            (asset['name'] as String? ?? '').toLowerCase().endsWith('.apk')) {
          apk = asset;
          break;
        }
      }
      final url = apk?['browser_download_url'];
      if (url is! String || url.isEmpty) return null;
      final downloadUrl = Uri.tryParse(url);
      if (downloadUrl == null || !isTrustedDownloadUrl(downloadUrl)) {
        return null;
      }

      String? sha256;
      final digest = apk?['digest'];
      if (digest is String && digest.toLowerCase().startsWith('sha256:')) {
        final hex = digest.substring('sha256:'.length).toLowerCase();
        if (RegExp(r'^[0-9a-f]{64}$').hasMatch(hex)) sha256 = hex;
      }

      return AppUpdate(
        version: tag.replaceFirst(RegExp(r'^[vV]'), ''),
        notes: (data['body'] as String? ?? '').trim(),
        downloadUrl: downloadUrl,
        sizeBytes: (apk?['size'] as num?)?.toInt() ?? 0,
        sha256: sha256,
      );
    } catch (_) {
      return null;
    }
  }
}

/// 只比较 x.y.z 三段数字，忽略 v 前缀与 +build；[latest] 更大才返回 true。
bool isNewerVersion(String latest, String current) {
  final a = _versionParts(latest);
  final b = _versionParts(current);
  for (var i = 0; i < 3; i++) {
    if (a[i] != b[i]) return a[i] > b[i];
  }
  return false;
}

List<int> _versionParts(String version) {
  final core = version.trim().replaceFirst(RegExp(r'^[vV]'), '').split('+').first;
  final parts = core.split('.').map((s) => int.tryParse(s) ?? 0).toList();
  while (parts.length < 3) {
    parts.add(0);
  }
  return parts;
}

final updateApiProvider = Provider<UpdateApi>((ref) => GitHubUpdateApi());
