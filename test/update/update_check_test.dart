import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shootlog/app.dart';
import 'package:shootlog/core/database/database.dart';
import 'package:shootlog/core/database/database_provider.dart';
import 'package:shootlog/features/auth/auth_controller.dart';
import 'package:shootlog/features/update/update_service.dart';

import '../helpers/auth_fakes.dart';

class _FakeUpdateApi implements UpdateApi {
  _FakeUpdateApi(this.result);

  final AppUpdate? result;
  int calls = 0;

  @override
  Future<AppUpdate?> fetchLatest() async {
    calls += 1;
    return result;
  }
}

AppDatabase _makeDb() {
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  return db;
}

Widget _buildApp(_FakeUpdateApi api) {
  return ProviderScope(
    overrides: [
      sessionStoreProvider.overrideWithValue(FakeSessionStore()),
      authApiProvider.overrideWithValue(FakeAuthApi()),
      databaseProvider.overrideWithValue(_makeDb()),
      updateApiProvider.overrideWithValue(api),
    ],
    child: const ShootLogApp(),
  );
}

Future<void> _openMeTab(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('tab_me')));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(
    find.byKey(const Key('check_update')),
    200,
    scrollable: find
        .byWidgetPredicate(
          (widget) =>
              widget is Scrollable && widget.axisDirection == AxisDirection.down,
        )
        .first,
  );
}

Future<void> _disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 1));
}

void main() {
  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: '拾光',
      packageName: 'top.lrevan.shootlog',
      version: '1.0.1',
      buildNumber: '2',
      buildSignature: 'sig',
    );
  });

  testWidgets('有新版本时弹出更新说明', (tester) async {
    final api = _FakeUpdateApi(
      AppUpdate(
        version: '1.0.2',
        notes: '修复若干问题\n新增检查更新',
        downloadUrl: Uri.parse('https://example.com/shootlog-1.0.2.apk'),
        sizeBytes: 66034393,
      ),
    );
    await tester.pumpWidget(_buildApp(api));
    await _openMeTab(tester);

    await tester.tap(find.byKey(const Key('check_update')));
    await tester.pumpAndSettle();

    expect(find.text('发现新版本'), findsOneWidget);
    expect(find.textContaining('v1.0.2'), findsWidgets);
    expect(find.text('修复若干问题\n新增检查更新'), findsOneWidget);
    expect(find.byKey(const Key('update_download')), findsOneWidget);
    expect(api.calls, 1);

    await tester.tap(find.byKey(const Key('update_later')));
    await tester.pumpAndSettle();
    expect(find.text('发现新版本'), findsNothing);

    await _disposeApp(tester);
  });

  testWidgets('已是最新版本时只提示', (tester) async {
    final api = _FakeUpdateApi(
      AppUpdate(
        version: '1.0.1',
        notes: '',
        downloadUrl: Uri.parse('https://example.com/shootlog-1.0.1.apk'),
        sizeBytes: 0,
      ),
    );
    await tester.pumpWidget(_buildApp(api));
    await _openMeTab(tester);

    await tester.tap(find.byKey(const Key('check_update')));
    await tester.pumpAndSettle();

    expect(find.text('已是最新版本 v1.0.1'), findsOneWidget);
    expect(find.text('发现新版本'), findsNothing);

    await _disposeApp(tester);
  });

  testWidgets('检查失败时提示且不影响页面', (tester) async {
    final api = _FakeUpdateApi(null);
    await tester.pumpWidget(_buildApp(api));
    await _openMeTab(tester);

    await tester.tap(find.byKey(const Key('check_update')));
    await tester.pumpAndSettle();

    expect(find.text('检查更新失败，请稍后再试'), findsOneWidget);
    expect(find.byKey(const Key('check_update')), findsOneWidget);

    await _disposeApp(tester);
  });
}
