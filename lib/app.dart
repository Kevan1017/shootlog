import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme.dart';
import 'features/auth/auth_controller.dart';
import 'features/backup/auto_backup_controller.dart';
import 'features/backup/auto_backup_scheduler.dart';
import 'features/backup/backup_providers.dart';
import 'features/data_overview/data_overview_providers.dart';
import 'features/home/home_shell.dart';

class ShootLogApp extends ConsumerStatefulWidget {
  const ShootLogApp({super.key});

  @override
  ConsumerState<ShootLogApp> createState() => _ShootLogAppState();
}

class _ShootLogAppState extends ConsumerState<ShootLogApp>
    with WidgetsBindingObserver {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // 只在前台触发：国产系统会强停后台进程，退后台传一半会留下半包。
    _timer = Timer.periodic(autoBackupMinInterval, (_) => _autoBackup());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoBackup();
      _dailySnapshot();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _autoBackup();
      _dailySnapshot();
    }
  }

  Future<void> _dailySnapshot() async {
    try {
      final saved = await ref
          .read(dailySnapshotServiceProvider)
          .runIfNeeded();
      if (saved) {
        unawaited(
          ref.read(dataMetaProvider.notifier).recordBackup(DateTime.now()),
        );
      }
    } catch (_) {
      // 每日快照失败不影响启动与本地使用。
    }
  }

  Future<void> _autoBackup() async {
    try {
      final auth = await ref.read(authControllerProvider.future);
      if (!mounted) return;
      await ref
          .read(autoBackupSettingsProvider.notifier)
          .runIfNeeded(loggedIn: auth.authenticated);
    } catch (_) {
      // 自动备份失败不阻断启动与本地使用。
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '拾光',
      debugShowCheckedModeBanner: false,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: buildLightTheme(),
      darkTheme: buildDarkTheme(),
      themeMode: ThemeMode.system,
      home: const HomeShell(),
    );
  }
}
