# sqflite_common_ffi_web_sqlite3mc_test

Encrypted databases on the web with `sqlite3mc.wasm` (SQLite3 Multiple
Ciphers): an example page and the browser tests of both wasm files
(`sqlite3.wasm` and `sqlite3mc.wasm`). Not published.

## Example

```bash
dart run tool/setup_web.dart   # as `dart run sqflite_common_ffi_web:setup --sqlite3mc`
dart pub global run webdev serve web:8080
```

`web/main.dart` opens `file:counter.db?vfs=multipleciphers-indexeddb` with
`PRAGMA key` in `onConfigure` and counts its runs.

## Tests

```bash
dart run tool/setup_web_tests.dart   # test/sqflite_sw.js, sqlite3.wasm, sqlite3mc.wasm
dart test -p chrome
```

- `sqlite3mc_web_test.dart` (shared worker), `sqlite3mc_no_web_worker_test.dart`,
  `sqlite3mc_opfs_test.dart`: a database encrypted with a password (wrong or
  missing password, quotes and other characters, changed, removed, added to
  a plain database, two databases with their own password, helpers), a plain
  one, a password without the `vfs` parameter; the shared worker one runs the
  sqflite suite on `sqlite3mc.wasm` too.
- `sqlite3_web_test.dart`: with `sqlite3.wasm`, the cipher vfs does not exist
  and a password alone is ignored (the database stays plain).

`run_ci` runs `tool/dev_build_setup.dart` before the tests. After changing the
worker code without a version change: `dart run tool/setup_web_tests_force.dart`.
