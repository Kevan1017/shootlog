import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../data/repositories/repository_providers.dart';

final projectListProvider = StreamProvider<List<Project>>(
  (ref) => ref.watch(projectRepositoryProvider).watchAll(),
);

final projectProvider = StreamProvider.family<Project?, int>(
  (ref, id) => ref.watch(projectRepositoryProvider).watchById(id),
);
