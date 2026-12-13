import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/core/widgets/time_picker_sheet.dart';

void main() {
  testWidgets('时间弹层返回初始分钟', (tester) async {
    int? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await showTimePickerSheet(
                    context,
                    title: '选择开始时间',
                    initialMinutes: 420,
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

    expect(find.byKey(const Key('time_picker_sheet')), findsOneWidget);

    await tester.tap(find.byKey(const Key('time_picker_confirm')));
    await tester.pumpAndSettle();

    expect(result, 420);
  });
}
