import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/database/database.dart';
import 'log_docx.dart';

abstract class LogExporter {
  Future<void> export({
    required String name,
    required List<DailyReport> reports,
  });
}

/// 生成 Word 文档并调起系统分享面板。
class DocxLogExporter implements LogExporter {
  @override
  Future<void> export({
    required String name,
    required List<DailyReport> reports,
  }) async {
    final bytes = buildDailyLogDocx(reports: reports);
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/${_fileName(name)}');
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile(
            file.path,
            mimeType:
                'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
          ),
        ],
        subject: name,
      ),
    );
  }

  String _fileName(String name) {
    final safe = name
        .replaceAll('–', '-')
        .replaceAll(RegExp(r'[\\/:*?"<>|\s]'), '');
    return '${safe.isEmpty ? '拍摄日志' : safe}.docx';
  }
}
