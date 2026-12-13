import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database.dart';
import '../../data/repositories/repository_providers.dart';

final spaceListProvider = StreamProvider<List<Space>>(
  (ref) => ref.watch(spaceRepositoryProvider).watchAll(),
);

final spaceProvider = StreamProvider.family<Space?, int>(
  (ref, id) => ref.watch(spaceRepositoryProvider).watchById(id),
);
