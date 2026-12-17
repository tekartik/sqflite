import 'package:sqflite_common_test/all_test.dart' as all;
import 'package:sqflite_common_test/sqflite_test.dart';
import 'package:test/test.dart';

/// Runs all the common tests (sqflite_common_test): what sqlite_async cannot
/// do is skipped by the flags of the test context
/// (`SqfliteFfiAsyncTestContext`).
void runFfiAsyncTests(SqfliteTestContext context) {
  group('all', () {
    all.run(context);
  });
}
