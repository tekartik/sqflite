@TestOn('vm')
library;

import 'package:sqflite_common_test/sqflite_test.dart';
import 'package:sqflite_common_ffi_async/sqflite_ffi_async.dart';
import 'package:sqflite_common_ffi_async_test/all_test.dart';
import 'package:test/test.dart';

var debugFfiAsync = false; //devWarning(true); // false
DatabaseFactory get testFfiAsyncFactory => debugFfiAsync
    // ignore: deprecated_member_use
    ? databaseFactoryFfiAsync.debugQuickLoggerWrapper()
    : databaseFactoryFfiAsync;

class SqfliteFfiAsyncTestContext extends SqfliteLocalTestContext {
  SqfliteFfiAsyncTestContext() : super(databaseFactory: testFfiAsyncFactory);
  @override
  bool get supportsUri => false;

  @override
  bool get supportsConcurrentRead => true;

  /// sqlite_async runs every statement in a transaction, where SQLite
  /// ignores `PRAGMA foreign_keys = ON`.
  @override
  bool get supportsForeignKeysPragma => false;

  /// Its databases call sqlite_async directly.
  @override
  bool get supportsInvokeMethod => false;

  /// sqlite_async runs every statement in a transaction of its own.
  @override
  bool get supportsManualTransaction => false;

  @override
  bool get supportsMultipleStatements => false;

  /// sqlite_async fails a call waiting for the transaction it is made from.
  @override
  bool get supportsLockWarning => false;

  /// Not supported yet (it needs a transaction kept open across calls).
  @override
  bool get supportsOnDowngradeDelete => false;

  /// Not detected yet: sqlite_async's own error, not transaction_closed.
  @override
  bool get supportsTransactionClosedDetection => false;
}

var ffiAsyncTestContext = SqfliteFfiAsyncTestContext();

void main() {
  /// Initialize ffi loader
  // sqfliteFfiInit();

  test('setup', () {
    expect(ffiAsyncTestContext.supportsConcurrentRead, true);
  });
  runFfiAsyncTests(ffiAsyncTestContext);
}
