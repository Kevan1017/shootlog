import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/core/widgets/option_row.dart';

void main() {
  testWidgets('有无清除按钮时字段行高度一致', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              OptionRow(
                key: const Key('row_plain'),
                label: '开始日期',
                value: '未设置',
                placeholder: true,
                onTap: () {},
              ),
              OptionRow(
                key: const Key('row_clear'),
                label: '开始日期',
                value: '2026-12-12',
                onTap: () {},
                onClear: () {},
              ),
            ],
          ),
        ),
      ),
    );

    final plain = tester.getSize(find.byKey(const Key('row_plain')));
    final clear = tester.getSize(find.byKey(const Key('row_clear')));

    expect(clear.height, plain.height);
  });
}
