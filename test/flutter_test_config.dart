import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/database_path_helper.dart';
import 'package:pkscope/services/database_service.dart';

/// Global Flutter test harness configuration.
///
/// Ensures any open SQLite test handles are closed and the current worker's
/// isolated `pkscope_test_dbs/proc_<pid>` temp directory is removed immediately
/// when the test worker finishes.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  // Register before testMain() so LIFO teardown ordering runs this after all
  // tests and file-level tearDownAll hooks in the worker have completed.
  tearDownAll(() async {
    try {
      await DatabaseService.instance.closeAppDatabaseForTesting();
    } catch (_) {}
    try {
      await DatabaseService.instance.closeUserDatabase();
    } catch (_) {}
    try {
      DatabasePathHelper.cleanupCurrentTestDirectory();
    } catch (_) {}
  });

  await testMain();
}
