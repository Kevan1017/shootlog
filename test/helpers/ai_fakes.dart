import 'package:shootlog/features/ai/ai_report_service.dart';

class FakeAiReportService implements AiReportService {
  FakeAiReportService({this.result = '生成的日志内容', this.error});

  final String result;
  final AiException? error;
  String? lastKeywords;
  DateTime? lastDate;

  @override
  Future<String> generate({
    required DateTime date,
    required String keywords,
  }) async {
    lastDate = date;
    lastKeywords = keywords;
    if (error != null) throw error!;
    return result;
  }
}
