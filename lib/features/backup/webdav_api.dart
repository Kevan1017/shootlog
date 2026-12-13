import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'webdav_config.dart';

class WebDavItem {
  const WebDavItem({
    required this.url,
    required this.name,
    required this.size,
    required this.modified,
    this.auto = false,
  });

  final String url;
  final String name;
  final int size;
  final DateTime? modified;
  final bool auto;
}

class WebDavException implements Exception {
  const WebDavException(this.message, {this.authFailed = false});

  final String message;
  final bool authFailed;

  @override
  String toString() => message;
}

class WebDavApi {
  WebDavApi({
    required this.config,
    http.Client? client,
    this.timeout = const Duration(seconds: 30),
  }) : _client = client ?? http.Client();

  final WebDavConfig config;
  final Duration timeout;
  final http.Client _client;

  /// 上传/下载整包时单独放宽，避免大备份在慢网络下被判超时。
  static const transferTimeout = Duration(minutes: 3);

  Map<String, String> get _auth => {
    'Authorization':
        'Basic ${base64Encode(utf8.encode('${config.username}:${config.password}'))}',
  };

  Uri get _folder {
    final uri = Uri.tryParse(config.backupFolderUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const WebDavException('云盘地址需使用 https://');
    }
    return uri;
  }

  /// 只允许访问与配置同源的备份文件，防止服务器返回的绝对地址
  /// 把凭据带到其它主机。
  Uri _itemUri(String url) {
    final uri = Uri.tryParse(url);
    final folder = _folder;
    if (uri == null ||
        uri.scheme != folder.scheme ||
        uri.host != folder.host) {
      throw const WebDavException('备份地址异常，已阻止访问');
    }
    return uri;
  }

  /// 创建备份目录；目录已存在时视为成功。
  Future<void> ensureFolder() async {
    final response = await _request('MKCOL', _folder);
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    if (response.statusCode == 405) return;
    if (response.statusCode == 409) {
      throw const WebDavException('无法创建备份目录，请先在云盘中创建该文件夹');
    }
    throw _error(response);
  }

  Future<List<WebDavItem>> list() async {
    final response = await _request(
      'PROPFIND',
      _folder,
      headers: {
        'Depth': '1',
        'Content-Type': 'application/xml; charset=utf-8',
      },
      body: utf8.encode(
        '<?xml version="1.0" encoding="utf-8"?>'
        '<d:propfind xmlns:d="DAV:"><d:prop>'
        '<d:getcontentlength/><d:getlastmodified/>'
        '</d:prop></d:propfind>',
      ),
    );
    if (response.statusCode == 404) {
      return const [];
    }
    if (response.statusCode != 207) {
      throw _error(response);
    }
    final items = _parseMultistatus(utf8.decode(response.bodyBytes));
    items.sort((a, b) {
      final left = a.modified ?? DateTime.fromMillisecondsSinceEpoch(0);
      final right = b.modified ?? DateTime.fromMillisecondsSinceEpoch(0);
      return right.compareTo(left);
    });
    return items;
  }

  Future<void> upload({required List<int> bytes, required String filename}) async {
    final response = await _request(
      'PUT',
      _folder.resolve(Uri.encodeComponent(filename)),
      headers: {'Content-Type': 'application/zip'},
      body: bytes,
      timeoutOverride: transferTimeout,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _error(response);
    }
  }

  Future<List<int>> download(WebDavItem item) async {
    final response = await _request(
      'GET',
      _itemUri(item.url),
      timeoutOverride: transferTimeout,
    );
    if (response.statusCode != 200) {
      throw _error(response);
    }
    return response.bodyBytes;
  }

  Future<void> delete(WebDavItem item) async {
    final response = await _request('DELETE', _itemUri(item.url));
    if (response.statusCode == 404) return;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _error(response);
    }
  }

  List<WebDavItem> _parseMultistatus(String xml) {
    final responsePattern = RegExp(
      r'<(?:[A-Za-z0-9]+:)?response\b[^>]*>([\s\S]*?)</(?:[A-Za-z0-9]+:)?response>',
      caseSensitive: false,
    );
    final hrefPattern = RegExp(
      r'<(?:[A-Za-z0-9]+:)?href\b[^>]*>([\s\S]*?)</(?:[A-Za-z0-9]+:)?href>',
      caseSensitive: false,
    );
    final sizePattern = RegExp(
      r'<(?:[A-Za-z0-9]+:)?getcontentlength\b[^>]*>\s*(\d+)\s*</',
      caseSensitive: false,
    );
    final modifiedPattern = RegExp(
      r'<(?:[A-Za-z0-9]+:)?getlastmodified\b[^>]*>([\s\S]*?)</',
      caseSensitive: false,
    );

    final items = <WebDavItem>[];
    for (final match in responsePattern.allMatches(xml)) {
      final block = match.group(1) ?? '';
      final href = hrefPattern.firstMatch(block)?.group(1)?.trim();
      if (href == null || href.endsWith('/')) continue;

      final resolved = _folder.resolve(href);
      if (resolved.scheme != _folder.scheme || resolved.host != _folder.host) {
        continue;
      }
      final name = resolved.pathSegments.isEmpty
          ? ''
          : resolved.pathSegments.last;
      final isAuto = name.startsWith('auto-shootlog-');
      if (!isAuto && !name.startsWith('shootlog-')) continue;
      if (!name.endsWith('.zip')) continue;

      final size = int.tryParse(sizePattern.firstMatch(block)?.group(1) ?? '');
      final modifiedRaw = modifiedPattern.firstMatch(block)?.group(1)?.trim();
      DateTime? modified;
      if (modifiedRaw != null) {
        try {
          modified = HttpDate.parse(modifiedRaw);
        } on FormatException {
          modified = null;
        }
      }

      items.add(
        WebDavItem(
          url: resolved.toString(),
          name: name,
          size: size ?? 0,
          modified: modified,
          auto: isAuto,
        ),
      );
    }
    return items;
  }

  Future<http.Response> _request(
    String method,
    Uri uri, {
    Map<String, String>? headers,
    List<int>? body,
    Duration? timeoutOverride,
  }) async {
    final request = http.Request(method, uri)
      ..headers.addAll(_auth)
      ..headers.addAll(headers ?? const {});
    if (body != null) {
      request.bodyBytes = body;
    }

    try {
      final response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(timeoutOverride ?? timeout);
      return response;
    } on WebDavException {
      rethrow;
    } on TimeoutException {
      throw const WebDavException('连接 WebDAV 服务器超时，请检查网络');
    } catch (_) {
      throw const WebDavException('无法连接 WebDAV 服务器，请检查网络和地址');
    }
  }

  WebDavException _error(http.Response response) {
    if (response.statusCode == 401) {
      return const WebDavException('账号或应用密码不正确', authFailed: true);
    }
    if (response.statusCode == 403) {
      return const WebDavException('云盘拒绝访问（403），请检查目录是否允许写入');
    }
    if (response.statusCode == 404) {
      return const WebDavException('找不到备份目录，请检查服务器地址');
    }
    if (response.statusCode == 507) {
      return const WebDavException('云盘空间不足或本月上传流量已用完');
    }
    return WebDavException('操作失败（HTTP ${response.statusCode}）');
  }
}
