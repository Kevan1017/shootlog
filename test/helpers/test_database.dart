import 'package:drift/native.dart';
import 'package:shootlog/core/database/database.dart';

AppDatabase openTestDatabase() => AppDatabase(NativeDatabase.memory());
