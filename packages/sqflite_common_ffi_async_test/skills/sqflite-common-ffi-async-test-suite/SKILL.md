---
name: sqflite-common-ffi-async-test-suite
description: >-
  Use when testing package:sqflite_common_ffi_async (the sqlite_async based
  sqflite DatabaseFactory) against the shared sqflite suite with
  sqflite_common_ffi_async_test: runFfiAsyncTests(context) (the whole
  shared suite), building the SqfliteTestContext (SqfliteLocalTestContext and
  the flags of what sqlite_async cannot do: supportsInvokeMethod,
  supportsManualTransaction, supportsMultipleStatements, supportsLockWarning,
  supportsForeignKeysPragma, supportsOnDowngradeDelete,
  supportsTransactionClosedDetection, supportsConcurrentRead, supportsUri),
  databaseFactoryFfiAsync / databaseFactoryFfiAsyncTest, and @TestOn('vm').
---

# Shared test suite for the ffi async factory (sqflite_common_ffi_async_test)

`sqflite_common_ffi_async_test` is a thin runner over `sqflite_common_test`: it
runs the whole shared sqflite suite on `sqflite_common_ffi_async` as a single
call, `runFfiAsyncTests(context)`. What sqlite_async cannot do is skipped by
the flags of the test context.

## Guidelines

* Dependency (not on pub.dev, `publish_to: none`), in `dev_dependencies`:
  ```yaml
  dev_dependencies:
    sqflite_common_ffi_async_test:
      git:
        url: https://github.com/tekartik/sqflite
        path: packages/sqflite_common_ffi_async_test
    sqflite_common_test:
      git:
        url: https://github.com/tekartik/sqflite
        path: sqflite_common_test
      version: '>=0.3.0'
  ```
  `sqflite_common_test` is needed for `SqfliteTestContext` /
  `SqfliteLocalTestContext`; `sqflite_common_ffi_async` for the factory.
* Single entry point:
  `package:sqflite_common_ffi_async_test/all_test.dart` exports
  `runFfiAsyncTests(SqfliteTestContext context)`. Call it at `main()` level,
  never inside `test()` or `setUp()`. It declares the whole shared suite
  (`sqflite_common_test` `all_test.dart`) in a `group('all', ...)`.
* Build the context with `SqfliteLocalTestContext` from
  `package:sqflite_common_test/sqflite_test.dart`, and set the flags that
  differ for this implementation (all `true` by default):
  * `supportsConcurrentRead => true`: reads run on a pool, not blocked by a
    write transaction.
  * `supportsUri => false`: no `file:` uri paths, unlike `databaseFactoryFfi`.
  * `supportsForeignKeysPragma => false`: every statement runs in a
    transaction, where SQLite ignores `PRAGMA foreign_keys = ON`.
  * `supportsInvokeMethod => false`: no sqflite method protocol
    (`invokeMethod`), which the protocol, service and logger tests intercept.
  * `supportsManualTransaction => false`: no `BEGIN` run by `execute` and
    ended by a later call.
  * `supportsMultipleStatements => false`: one statement per `execute`.
  * `supportsLockWarning => false`: a database call made from a transaction
    action fails at once (a `LockError`) instead of waiting for it.
  * `supportsOnDowngradeDelete => false`: `onDatabaseDowngradeDelete` is not
    supported yet (it needs a transaction kept open across calls).
  * `supportsTransactionClosedDetection => false`: once SQLite ended a
    transaction by itself, the next call fails with sqlite_async's own error,
    not `transaction_closed` (not detected yet).
* The busy commit tests skip themselves in WAL journal mode (the sqlite_async
  default): a reader does not block a COMMIT there.
* Factory: `databaseFactoryFfiAsync` from
  `package:sqflite_common_ffi_async/sqflite_ffi_async.dart`;
  `databaseFactoryFfiAsyncTest` is the same implementation with a separate tag
  when a test must not share state with application code. No `sqfliteFfiInit()`
  call is needed, contrary to `sqflite_common_ffi`.
* VM only: put `@TestOn('vm')` before `library;`. Run with `dart test`
  (or `flutter test` in a Flutter package). The suite is file based, so it
  writes under the factory's databases path; give a parallel second suite file
  its own path with `setDatabasesPath` in an `async` `main()`.
* Single shared suites can also be run straight from `sqflite_common_test`
  (`raw_test.run(context)`, `walTests(context)`...) when narrowing down a
  failure; see the `sqflite-common-test-suite` skill for the full list.
* Debugging a failing test: wrap the factory in
  `databaseFactoryFfiAsync.debugQuickLoggerWrapper()` (deprecated, dev only,
  needs an `// ignore: deprecated_member_use`) to print every invoked method.

## Examples

### Suite run (CI)

```dart
@TestOn('vm')
library;

import 'package:sqflite_common_ffi_async/sqflite_ffi_async.dart';
import 'package:sqflite_common_ffi_async_test/all_test.dart';
import 'package:sqflite_common_test/sqflite_test.dart';
import 'package:test/test.dart';

class SqfliteFfiAsyncTestContext extends SqfliteLocalTestContext {
  SqfliteFfiAsyncTestContext()
    : super(databaseFactory: databaseFactoryFfiAsync);

  @override
  bool get supportsConcurrentRead => true;

  @override
  bool get supportsUri => false;

  @override
  bool get supportsForeignKeysPragma => false;

  @override
  bool get supportsInvokeMethod => false;

  @override
  bool get supportsManualTransaction => false;

  @override
  bool get supportsMultipleStatements => false;

  @override
  bool get supportsLockWarning => false;

  @override
  bool get supportsOnDowngradeDelete => false;

  @override
  bool get supportsTransactionClosedDetection => false;
}

void main() {
  runFfiAsyncTests(SqfliteFfiAsyncTestContext());
}
```

### Narrowing down: one shared suite only

```dart
@TestOn('vm')
library;

import 'package:sqflite_common_ffi_async/sqflite_ffi_async.dart';
import 'package:sqflite_common_test/raw_test.dart' as raw_test;
import 'package:sqflite_common_test/sqflite_test.dart';
import 'package:sqflite_common_test/transaction_test.dart' as transaction_test;
import 'package:test/test.dart';

void main() {
  // The context of the suite run above, with its flags.
  var context = SqfliteFfiAsyncTestContext();
  raw_test.run(context);
  transaction_test.run(context);
}
```

### Own concurrency test on top of the same context

```dart
@TestOn('vm')
library;

import 'dart:async';

import 'package:sqflite_common_ffi_async/sqflite_ffi_async.dart';
import 'package:sqflite_common_test/sqflite_test.dart';
import 'package:test/test.dart';

void main() {
  var context = SqfliteLocalTestContext(
    databaseFactory: databaseFactoryFfiAsync,
  );

  test('two read transactions overlap', () async {
    var path = await context.initDeleteDb('concurrent_read.db');
    var db = await context.databaseFactory.openDatabase(path);
    try {
      await db.execute('CREATE TABLE Item (id INTEGER PRIMARY KEY, name TEXT)');
      var first = Completer<void>();
      var second = Completer<void>();

      unawaited(
        db.readTransaction((txn) async {
          first.complete();
          await second.future; // held open while the second one runs
        }),
      );
      await first.future;
      await db.readTransaction((txn) async {
        expect(await txn.query('Item'), isEmpty);
        second.complete();
      });
    } finally {
      await db.close();
    }
  });
}
```
