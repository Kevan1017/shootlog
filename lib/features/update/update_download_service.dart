import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'update_service.dart';

class UpdateDownloadException implements Exception {
  const UpdateDownloadException(this.code);

  final String code;

  @override
  String toString() => 'UpdateDownloadException($code)';
}

class UpdateCancelledException implements Exception {
  const UpdateCancelledException();

  @override
  String toString() => 'UpdateCancelledException';
}

class UpdateCancelToken {
  final _completer = Completer<void>();
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  Future<void> get whenCancelled => _completer.future;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    if (!_completer.isCompleted) _completer.complete();
  }
}

class UpdateDownloadProgress {
  const UpdateDownloadProgress({required this.received, required this.total});

  final int received;
  final int total;

  double get fraction {
    if (total <= 0) return 0;
    return (received / total).clamp(0.0, 1.0);
  }
}

class DownloadedApk {
  const DownloadedApk({
    required this.file,
    required this.sizeBytes,
    required this.sha256,
  });

  final File file;
  final int sizeBytes;
  final String? sha256;

  String get path => file.path;
}

typedef UpdateDirectoryProvider = Future<Directory> Function();

class UpdateDownloadService {
  UpdateDownloadService({
    http.Client? client,
    UpdateDirectoryProvider? directoryProvider,
  }) : _client = client ?? http.Client(),
       _directoryProvider = directoryProvider ?? _defaultDirectory;

  static const _connectTimeout = Duration(seconds: 15);
  static const _idleTimeout = Duration(seconds: 30);

  final http.Client _client;
  final UpdateDirectoryProvider _directoryProvider;

  Future<Directory> directory() => _directoryProvider();

  static Future<Directory> _defaultDirectory() async {
    final temp = await getTemporaryDirectory();
    return Directory(p.join(temp.path, 'update'));
  }

  static String apkName(String version) {
    final safe = version.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
    return 'shootlog-$safe.apk';
  }

  File _apkFile(Directory dir, AppUpdate update) =>
      File(p.join(dir.path, apkName(update.version)));

  File _partFile(Directory dir, AppUpdate update) =>
      File('${_apkFile(dir, update).path}.part');

  File _metaFile(Directory dir, AppUpdate update) =>
      File('${_apkFile(dir, update).path}.part.meta');

  Future<int> partialSize(AppUpdate update) async {
    try {
      final dir = await _directoryProvider();
      final part = _partFile(dir, update);
      final meta = _metaFile(dir, update);
      if (!await part.exists() || !await _metaMatches(meta, update)) return 0;
      final length = await part.length();
      if (length <= 0) return 0;
      if (update.sizeBytes > 0 && length >= update.sizeBytes) return 0;
      return length;
    } catch (_) {
      return 0;
    }
  }

  Future<DownloadedApk?> findReady(AppUpdate update) async {
    try {
      final dir = await _directoryProvider();
      final apk = _apkFile(dir, update);
      if (!await apk.exists()) return null;
      final length = await apk.length();
      if (update.sizeBytes > 0 && length != update.sizeBytes) {
        await _deleteIfExists(apk);
        return null;
      }
      if (update.sha256 != null) {
        final actual = await _sha256(apk);
        if (actual != update.sha256) {
          await _deleteIfExists(apk);
          return null;
        }
      }
      return DownloadedApk(file: apk, sizeBytes: length, sha256: update.sha256);
    } catch (_) {
      return null;
    }
  }

  Future<DownloadedApk> download(
    AppUpdate update, {
    UpdateCancelToken? cancelToken,
    void Function(UpdateDownloadProgress progress)? onProgress,
  }) async {
    if (!isTrustedDownloadUrl(update.downloadUrl)) {
      throw const UpdateDownloadException('untrusted_url');
    }
    final token = cancelToken ?? UpdateCancelToken();
    final dir = await _directoryProvider();
    if (!await dir.exists()) await dir.create(recursive: true);
    await cleanupOtherVersions(update.version);

    final apk = _apkFile(dir, update);
    final part = _partFile(dir, update);
    final meta = _metaFile(dir, update);
    if (await apk.exists()) await _deleteIfExists(apk);

    var existing = 0;
    if (await part.exists() && await _metaMatches(meta, update)) {
      existing = await part.length();
      if (update.sizeBytes > 0 && existing >= update.sizeBytes) {
        await _deleteIfExists(part);
        await _deleteIfExists(meta);
        existing = 0;
      }
    } else {
      await _deleteIfExists(part);
      await _deleteIfExists(meta);
    }

    for (var attempt = 0; attempt < 2; attempt++) {
      if (token.isCancelled) throw const UpdateCancelledException();
      final offset = attempt == 0 ? existing : 0;
      final request = http.Request('GET', update.downloadUrl);
      if (offset > 0) request.headers['Range'] = 'bytes=$offset-';

      http.StreamedResponse response;
      try {
        final race = Completer<http.StreamedResponse>();
        token.whenCancelled.then((_) {
          if (!race.isCompleted) {
            race.completeError(const UpdateCancelledException());
          }
        });
        _client.send(request).timeout(_connectTimeout).then(
          (value) {
            if (race.isCompleted) {
              unawaited(value.stream.drain<void>().catchError((_) {}));
              return;
            }
            race.complete(value);
          },
          onError: (Object error, StackTrace stack) {
            if (!race.isCompleted) race.completeError(error, stack);
          },
        );
        response = await race.future;
      } on UpdateCancelledException {
        rethrow;
      } on TimeoutException {
        throw const UpdateDownloadException('network_timeout');
      } catch (_) {
        throw const UpdateDownloadException('network_error');
      }
      if (token.isCancelled) {
        unawaited(response.stream.listen(null).cancel());
        throw const UpdateCancelledException();
      }

      if (offset > 0 && response.statusCode == 416) {
        await response.stream.drain<void>().catchError((_) {});
        await _deleteIfExists(part);
        await _deleteIfExists(meta);
        existing = 0;
        continue;
      }
      if (response.statusCode != 200 && response.statusCode != 206) {
        await response.stream.drain<void>().catchError((_) {});
        throw const UpdateDownloadException('http_error');
      }

      final append = response.statusCode == 206 && offset > 0;
      if (!append) {
        await _deleteIfExists(part);
        existing = 0;
      }
      final total = _totalBytes(update, response, append ? offset : 0);
      await meta.writeAsString(
        jsonEncode({
          'url': update.downloadUrl.toString(),
          'size': update.sizeBytes,
          'sha256': update.sha256,
        }),
        flush: true,
      );

      var received = append ? offset : 0;
      final sink = part.openWrite(
        mode: append ? FileMode.append : FileMode.write,
      );
      var lastPercent = -1;
      var lastEmit = DateTime.fromMillisecondsSinceEpoch(0);
      void emit({bool force = false}) {
        final callback = onProgress;
        if (callback == null) return;
        final percent = total > 0 ? received * 100 ~/ total : -1;
        final now = DateTime.now();
        if (!force &&
            percent == lastPercent &&
            now.difference(lastEmit).inMilliseconds < 200) {
          return;
        }
        lastPercent = percent;
        lastEmit = now;
        callback(UpdateDownloadProgress(received: received, total: total));
      }

      emit(force: true);
      final done = Completer<void>();
      Timer? idle;
      late final StreamSubscription<List<int>> sub;
      void fail(Object error) {
        idle?.cancel();
        if (!done.isCompleted) done.completeError(error);
      }

      void armIdle() {
        idle?.cancel();
        idle = Timer(_idleTimeout, () {
          sub.cancel();
          fail(const UpdateDownloadException('network_timeout'));
        });
      }

      armIdle();
      sub = response.stream.listen(
        (chunk) {
          if (token.isCancelled) {
            sub.cancel();
            fail(const UpdateCancelledException());
            return;
          }
          armIdle();
          try {
            sink.add(chunk);
          } catch (_) {
            sub.cancel();
            fail(const UpdateDownloadException('write_failed'));
            return;
          }
          received += chunk.length;
          if (total > 0 && received > total) {
            sub.cancel();
            fail(const UpdateDownloadException('size_mismatch'));
            return;
          }
          emit();
        },
        onError: (Object _, StackTrace _) {
          fail(const UpdateDownloadException('network_error'));
        },
        onDone: () {
          idle?.cancel();
          if (!done.isCompleted) done.complete();
        },
        cancelOnError: true,
      );
      unawaited(
        token.whenCancelled.then((_) {
          sub.cancel();
          fail(const UpdateCancelledException());
        }),
      );

      try {
        await done.future;
      } catch (error) {
        idle?.cancel();
        try {
          await sink.close();
        } catch (_) {}
        if (error is UpdateCancelledException) {
          await _deleteIfExists(part);
          await _deleteIfExists(meta);
        }
        rethrow;
      }
      idle?.cancel();
      try {
        await sink.close();
      } catch (_) {
        await _deleteIfExists(part);
        await _deleteIfExists(meta);
        throw const UpdateDownloadException('write_failed');
      }

      if (update.sizeBytes > 0 && received != update.sizeBytes) {
        await _deleteIfExists(part);
        await _deleteIfExists(meta);
        throw const UpdateDownloadException('size_mismatch');
      }
      if (update.sha256 != null) {
        final actual = await _sha256(part);
        if (actual != update.sha256) {
          await _deleteIfExists(part);
          await _deleteIfExists(meta);
          throw const UpdateDownloadException('digest_mismatch');
        }
      }

      emit(force: true);
      await _deleteIfExists(apk);
      await part.rename(apk.path);
      await _deleteIfExists(meta);
      return DownloadedApk(
        file: apk,
        sizeBytes: received,
        sha256: update.sha256,
      );
    }
    throw const UpdateDownloadException('download_failed');
  }

  int _totalBytes(AppUpdate update, http.StreamedResponse response, int offset) {
    if (update.sizeBytes > 0) return update.sizeBytes;
    final range = response.headers['content-range'];
    if (range != null) {
      final match = RegExp(r'/(\d+)$').firstMatch(range);
      final parsed = int.tryParse(match?.group(1) ?? '');
      if (parsed != null) return parsed;
    }
    final length = response.contentLength;
    if (length != null) {
      return response.statusCode == 206 ? offset + length : length;
    }
    return 0;
  }

  Future<bool> _metaMatches(File meta, AppUpdate update) async {
    try {
      if (!await meta.exists()) return false;
      final data = jsonDecode(await meta.readAsString());
      if (data is! Map) return false;
      return data['url'] == update.downloadUrl.toString() &&
          data['size'] == update.sizeBytes &&
          data['sha256'] == update.sha256;
    } catch (_) {
      return false;
    }
  }

  Future<String> _sha256(File file) async {
    final sink = _DigestSink();
    final output = sha256.startChunkedConversion(sink);
    await for (final chunk in file.openRead()) {
      output.add(chunk);
    }
    output.close();
    return (sink.value ?? sha256.convert(const [])).toString();
  }

  Future<void> clear(AppUpdate update) async {
    final dir = await _directoryProvider();
    await _deleteIfExists(_apkFile(dir, update));
    await _deleteIfExists(_partFile(dir, update));
    await _deleteIfExists(_metaFile(dir, update));
  }

  Future<void> cleanupOtherVersions(String currentVersion) async {
    try {
      final dir = await _directoryProvider();
      if (!await dir.exists()) return;
      final keep = apkName(currentVersion);
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final name = p.basename(entity.path);
        if (!name.startsWith('shootlog-')) continue;
        if (name == keep || name.startsWith('$keep.')) continue;
        await _deleteIfExists(entity);
      }
    } catch (_) {}
  }

  Future<void> cleanupStale({
    Duration maxAge = const Duration(days: 3),
  }) async {
    try {
      final dir = await _directoryProvider();
      if (!await dir.exists()) return;
      final now = DateTime.now();
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final modified = await entity.lastModified();
        if (now.difference(modified) > maxAge) {
          await _deleteIfExists(entity);
        }
      }
    } catch (_) {}
  }

  Future<void> _deleteIfExists(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
}

class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) {
    value = data;
  }

  @override
  void close() {}
}
