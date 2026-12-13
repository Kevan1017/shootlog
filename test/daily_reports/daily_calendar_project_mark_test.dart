import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/core/theme.dart';
import 'package:shootlog/features/daily_reports/daily_calendar.dart';

Future<void> _pumpCalendar(
  WidgetTester tester, {
  required Set<DateTime> projectDates,
  Set<DateTime> reportDates = const {},
  Set<DateTime> logDates = const {},
  Set<DateTime> todoDates = const {},
}) async {
  final day = DateTime(2026, 11, 2);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildLightTheme(),
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: DailyCalendar(
                initialMonth: DateTime(2026, 11, 1),
                selected: day,
                reportDates: reportDates,
                logDates: logDates,
                todoDates: todoDates,
                projectDates: projectDates,
                summaryFor: (_) => (summary: '本月测试', detail: null),
                onSelect: (_) {},
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('项目排期显示紫色短横线并加入图例', (tester) async {
    final day = DateTime(2026, 11, 2);
    await _pumpCalendar(tester, projectDates: {day});

    expect(
      find.byKey(const ValueKey('mark_project_2026-11-02')),
      findsOneWidget,
    );
    expect(find.text('项目'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('项目标记与日志、工时、待办标记可同时出现', (tester) async {
    final day = DateTime(2026, 11, 2);
    await _pumpCalendar(
      tester,
      projectDates: {day},
      reportDates: {day},
      logDates: {day},
      todoDates: {day},
    );

    expect(
      find.byKey(const ValueKey('mark_report_2026-11-02')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('mark_hours_2026-11-02')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('mark_todo_2026-11-02')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('mark_project_2026-11-02')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
