import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/app.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/core/database/database_provider.dart';
import 'package:shootlog/features/auth/auth_controller.dart';
import 'package:shootlog/features/auth/auth_session.dart';

import '../helpers/auth_fakes.dart';

const _session = AuthSession(
  token: 'token-1',
  userId: 'user-1',
  identity: 'k@example.com',
);

void main() {
  testWidgets('月份跟手翻页：两页并排，日历几何不变', (tester) async {
    tester.view.physicalSize = const Size(1800, 3000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(FakeSessionStore(_session)),
          authApiProvider.overrideWithValue(FakeAuthApi()),
          databaseProvider.overrideWithValue(db),
        ],
        child: const ShootLogApp(),
      ),
    );
    await tester.pumpAndSettle();

    final now = DateTime.now();
    final next = DateTime(now.year, now.month + 1, 1);
    final oldKey = ValueKey('${now.year}-${now.month}');
    final newKey = ValueKey('${next.year}-${next.month}');
    final calendar = find.byKey(const Key('daily_calendar'));
    final rect = tester.getRect(calendar);

    // 先拖到一半，检查两页并排、页面宽度没有被拉伸。
    final gesture = await tester.startGesture(tester.getCenter(calendar));
    await gesture.moveBy(const Offset(-40, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(-110, 0));
    await tester.pump();

    final oldLeft = tester.getTopLeft(find.byKey(oldKey)).dx;
    final newLeft = tester.getTopLeft(find.byKey(newKey)).dx;
    expect(newLeft - oldLeft, closeTo(rect.width, 1));

    // 松手翻到下一月。
    await gesture.moveBy(const Offset(-220, 0));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(find.text('${next.year}年${next.month}月'), findsOneWidget);
    expect(tester.getRect(calendar).height, closeTo(rect.height, 0.5));

    await tester.pumpWidget(const SizedBox.shrink());
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  });
}
