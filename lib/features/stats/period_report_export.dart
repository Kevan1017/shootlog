import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../daily_reports/log_docx.dart';

abstract class PeriodReportExporter {
  Future<void> export({required String name, required String content});
}

/// 把周期摘要写成 Word 文档并调起系统分享面板。
class DocxPeriodReportExporter implements PeriodReportExporter {
  @override
  Future<void> export({required String name, required String content}) async {
    final bytes = buildSummaryDocx(content: content);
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
    return '${safe.isEmpty ? '周期汇总' : safe}.docx';
  }
}

final periodReportExporterProvider = Provider<PeriodReportExporter>(
  (ref) => DocxPeriodReportExporter(),
);
