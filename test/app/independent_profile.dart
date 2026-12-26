import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:lingfer/core/db/app_database.dart';

/// Simulate a second account without sharing an executor with the first one.
/// Leave warnings enabled for all other database creation, including any
/// accidental extra connection opened by the app under test.
AppDatabase independentProfile() {
  final previous = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
  try {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    return AppDatabase.inMemory();
  } finally {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = previous;
  }
}
