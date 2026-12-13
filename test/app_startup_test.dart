import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/app.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/core/database/database_provider.dart';
import 'package:shootlog/features/auth/auth_api.dart';
import 'package:shootlog/features/auth/auth_controller.dart';
import 'package:shootlog/features/auth/auth_session.dart';

import 'helpers/auth_fakes.dart';

const _session = AuthSession(
  token: 'token-1',
  userId: 'user-1',
  identity: 'k@example.com',
);

AppDatabase makeDb() {
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  return db;
}

Widget buildApp({
  required FakeSessionStore store,
  required FakeAuthApi api,
  required AppDatabase db,
}) {
  return ProviderScope(
    overrides: [
      sessionStoreProvider.overrideWithValue(store),
      authApiProvider.overrideWithValue(api),
      databaseProvider.overrideWithValue(db),
    ],
    child: const ShootLogApp(),
  );
}

Future<void> disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 1));
}

void main() {
  testWidgets('本地无 token 时启动进入首页，可从我的登录', (tester) async {
    await tester.pumpWidget(
      buildApp(store: FakeSessionStore(), api: FakeAuthApi(), db: makeDb()),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('home_datetime')), findsOneWidget);
    expect(find.byKey(const Key('login_identity')), findsNothing);

    await tester.tap(find.byKey(const Key('tab_me')));
    await tester.pumpAndSettle();
    expect(find.text('未登录'), findsOneWidget);

    await tester.tap(find.byKey(const Key('login_entry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login_identity')), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('本地有 token 时默认进入首页，可进入日志与项目', (tester) async {
    await tester.pumpWidget(
      buildApp(
        store: FakeSessionStore(_session),
        api: FakeAuthApi(),
        db: makeDb(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('home_datetime')), findsOneWidget);
    expect(find.byKey(const Key('daily_calendar')), findsOneWidget);
    expect(find.byKey(const Key('tab_home')), findsOneWidget);

    await tester.tap(find.byKey(const Key('open_log_list')));
    await tester.pumpAndSettle();
    expect(find.text('还没有记录'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tab_projects')));
    await tester.pumpAndSettle();
    expect(find.text('还没有项目'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('从我的页登录成功后返回并写入 token', (tester) async {
    final store = FakeSessionStore();
    await tester.pumpWidget(
      buildApp(store: store, api: FakeAuthApi(), db: makeDb()),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('tab_me')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('login_entry')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('login_identity')),
      'k@example.com',
    );
    await tester.enterText(find.byKey(const Key('login_password')), 'secret');
    await tester.tap(find.byKey(const Key('login_submit')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('login_identity')), findsNothing);
    expect(find.text('k@example.com'), findsOneWidget);
    expect(store.session!.identity, 'k@example.com');

    await disposeApp(tester);
  });

  testWidgets('登录失败时留在登录页并提示错误', (tester) async {
    final store = FakeSessionStore();
    await tester.pumpWidget(
      buildApp(
        store: store,
        api: FakeAuthApi(
          signInError: const AuthException('账号或密码不正确'),
        ),
        db: makeDb(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('tab_me')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('login_entry')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('login_identity')),
      'k@example.com',
    );
    await tester.enterText(find.byKey(const Key('login_password')), 'wrong');
    await tester.tap(find.byKey(const Key('login_submit')));
    await tester.pumpAndSettle();

    expect(find.text('账号或密码不正确'), findsOneWidget);
    expect(find.byKey(const Key('login_submit')), findsOneWidget);
    expect(store.session, isNull);

    await disposeApp(tester);
  });

  testWidgets('左右滑动切换底部 Tab', (tester) async {
    await tester.pumpWidget(
      buildApp(
        store: FakeSessionStore(_session),
        api: FakeAuthApi(),
        db: makeDb(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.fling(
      find.byKey(const Key('home_datetime')),
      const Offset(-400, 0),
      1200,
    );
    await tester.pumpAndSettle();
    expect(find.text('还没有项目'), findsOneWidget);

    await tester.fling(find.text('还没有项目'), const Offset(400, 0), 1200);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home_datetime')), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('我的页包含账号、AI 设置与退出登录', (tester) async {
    await tester.pumpWidget(
      buildApp(
        store: FakeSessionStore(_session),
        api: FakeAuthApi(),
        db: makeDb(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('tab_me')));
    await tester.pumpAndSettle();

    expect(find.text('账号'), findsOneWidget);
    expect(find.text('k@example.com'), findsOneWidget);
    expect(find.text('AI 设置'), findsOneWidget);
    expect(find.text('空间管理'), findsNothing);
    expect(find.text('收入记录'), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const Key('sign_out')),
      200,
      scrollable: find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .first,
    );
    expect(find.byKey(const Key('sign_out')), findsOneWidget);

    await disposeApp(tester);
  });
}
