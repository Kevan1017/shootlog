import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/core/format.dart';
import 'package:shootlog/core/theme.dart';
import 'package:shootlog/core/widgets/date_time_picker_sheet.dart';

Future<DateTime? Function()> _openPicker(
  WidgetTester tester,
  DateTime initial,
) async {
  DateTime? result;
  await tester.pumpWidget(
    MaterialApp(
      theme: buildLightTheme(),
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                result = await showDateTimePickerSheet(
                  context,
                  initial: initial,
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return () => result;
}

void main() {
  testWidgets('选择器默认停在本来的时间，确定后原样返回', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final initial = DateTime(2030, 6, 18, 9, 45);
    final result = await _openPicker(tester, initial);

    expect(find.byType(DateTimePickerSheet), findsOneWidget);
    expect(find.textContaining('6月18日'), findsWidgets);

    await tester.tap(find.byKey(const Key('picker_confirm')));
    await tester.pumpAndSettle();

    expect(result(), initial);
  });

  testWidgets('日期从今天开始，标签带年份，不能往前选', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final result = await _openPicker(tester, today);

    expect(
      find.text(
        '${today.year}年${today.month}月${today.day}日 ${weekdayLabel(today)}',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('${today.year - 1}年'), findsNothing);

    await tester.tap(find.byKey(const Key('picker_confirm')));
    await tester.pumpAndSettle();

    expect(result(), today);
  });
}
