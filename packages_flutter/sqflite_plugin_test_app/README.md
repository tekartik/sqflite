# sqflite_plugin_test_app

Runs `sqflite_common_test` on the sqflite plugin (Android, iOS, macOS),
without ffi (the ffi twin is `sqflite_ffi_test_app`).

The platform folders are generated and git ignored, the tool scripts create
them (`dart run tool/flutter_create.dart`).

## The example app

`flutter run` (`lib/main.dart`) starts the sqflite example app
(`sqflite_example_common`) with the choice of the factory its test pages run
on, as the global `databaseFactory`:

- `sqflite plugin`: `databaseFactorySqflitePlugin`, the default,
- `sqflite plugin WAL`: `databaseFactorySqflitePluginWal`, write-ahead
  logging managed by Android, set at each open on iOS and macOS.

Going back to the first page allows picking the other one.

The device is `SQFLITE_TEST_DEVICE_ID` when set (`ds env var set
SQFLITE_TEST_DEVICE_ID emulator-5554`), the only phone, emulator or simulator
connected, or the one picked in the list.

## Integration test (results and exit code on the host)

```bash
dart run tool/run_integration_tests.dart
# On an iPhone simulator (macOS only), booted when none is; a run stuck for
# 15 min is killed and run again once with -v (-v: the first run too, as the CI)
dart run tool/run_integration_tests_ios_simulator.dart
# On the host (linux, macos or windows; macOS is the only desktop the sqflite
# plugin implements)
dart run tool/run_integration_tests_host.dart
# or
flutter test integration_test -d <device id>
```

The CI runs it on an Android emulator, an iPhone simulator and macOS
(`.github/workflows/run_ci_plugin_integration_test.yml` at the root of the
repository).

## Console runner (results in the `flutter run` console)

```bash
dart run tool/run_test_runner.dart
# On the host (linux, macos or windows)
dart run tool/run_test_runner_host.dart
# or
flutter run -t lib/main_sqflite_plugin_test_runner.dart -d <device id>
```

The tools quit once the tests are done (exit code 1 if some failed). With
`--no-quit` they stay attached: the console input goes to `flutter run`, `R` +
Enter runs the tests again, `q` + Enter quits.
