import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'features/backup/restore_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await RestoreService.completePendingRestore();
  runApp(const ProviderScope(child: ShootLogApp()));
}
