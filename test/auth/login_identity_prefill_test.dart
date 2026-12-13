import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shootlog/features/auth/auth_controller.dart';
import 'package:shootlog/features/auth/login_page.dart';

import '../helpers/auth_fakes.dart';

Future<void> pumpLogin(WidgetTester tester, FakeSessionStore store) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionStoreProvider.overrideWithValue(store),
        authApiProvider.overrideWithValue(FakeAuthApi()),
      ],
      child: const MaterialApp(home: LoginPage()),
    ),
  );
  await tester.pumpAndSettle();
}

String? fieldText(WidgetTester tester, Key key) => tester
    .widget<TextField>(
      find.descendant(of: find.byKey(key), matching: find.byType(TextField)),
    )
    .controller
    ?.text;

void main() {
  testWidgets('登录页预填上次账号，密码为空', (tester) async {
    await pumpLogin(tester, FakeSessionStore(null, 'k@example.com'));

    expect(fieldText(tester, const Key('login_identity')), 'k@example.com');
    expect(fieldText(tester, const Key('login_password')), isEmpty);
  });

  testWidgets('没有历史账号时不预填', (tester) async {
    await pumpLogin(tester, FakeSessionStore());

    expect(fieldText(tester, const Key('login_identity')), isEmpty);
  });
}
