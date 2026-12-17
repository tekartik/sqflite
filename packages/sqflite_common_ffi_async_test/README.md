# sqflite_common_ffi_async_test

Runs the shared sqflite test suite (`sqflite_common_test`) on
`sqflite_common_ffi_async` (the `sqlite_async` based factory). Not published.

```bash
dart test
```

`runFfiAsyncTests(context)` in `lib/all_test.dart` runs the whole shared suite;
what sqlite_async cannot do is skipped by the flags of the test context
(`SqfliteFfiAsyncTestContext` in `test/sqflite_ffi_async_test.dart`), see the
`sqflite-common-ffi-async-test-suite` skill.
