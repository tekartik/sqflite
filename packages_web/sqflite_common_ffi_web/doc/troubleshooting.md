## sqlite3 Troubleshooting

sqlite3 v3 is supported since v1.1.0. Since 1.3.2, sqlite3 3.9.3 or later is
required (the setup downloads `sqlite3.wasm`, and `sqlite3mc.wasm` with
`--sqlite3mc`, from the sqlite3 3.9.3 release): run
`dart run sqflite_common_ffi_web:setup` again after upgrading.

```yaml
dependencies:
  sqflite_common_ffi_web: ^1.1.0
```

If you want to remain on sqlite3 v2 (pre 3.0.0) you can use:

```yaml
dependencies:
  sqflite_common_ffi_web: ^1.0.2
```
