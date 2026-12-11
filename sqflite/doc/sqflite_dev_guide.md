# Development guide

## Check list

* format and analyze each package changed (no warning, no info):
  `dart run dev_build:run_ci@ --format --analyze <package_dir>`
* run the tests (Dart tests of `sqflite_common`, `sqflite_common_test` on ffi)
* run the example

## Publishing

    flutter packages pub publish
    
## Testing

### Integration tests

Check [sqflite_test_app](../../sqflite_test_app/README.md).

Also, from the `example` folder, you should be able to run the native tests
on a device or a simulator using:

    flutter drive --driver=test_driver/integration_test.dart --target=integration_test/sqflite_test.dart

### Github Branches

Development is done on the `master` branch, published versions are tagged
there.

[![pub package](https://img.shields.io/pub/v/sqflite.svg)](https://pub.dev/packages/sqflite)
