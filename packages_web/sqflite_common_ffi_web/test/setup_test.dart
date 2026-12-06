@TestOn('vm')
library;

import 'dart:io';

import 'package:path/path.dart';
import 'package:process_run/shell.dart';
import 'package:sqflite_common_ffi_web/src/constant.dart';
import 'package:sqflite_common_ffi_web/src/setup/setup_io.dart';
import 'package:sqflite_common_ffi_web/src/setup/sqlite3_wasm_version.dart';
import 'package:test/test.dart';

void deleteFileSync(String path) {
  try {
    File(path).deleteSync();
  } catch (_) {}
}

void main() {
  late String dir;
  void checkBuiltFilesSync({bool exists = true}) {
    expect(File(join(dir, sqfliteSharedWorkerJsFile)).existsSync(), exists);
    expect(File(join(dir, sqlite3WasmFile)).existsSync(), exists);
  }

  void deleteBuiltFilesSync() {
    deleteFileSync(join(dir, sqfliteSharedWorkerJsFile));
    deleteFileSync(join(dir, sqlite3WasmFile));
    checkBuiltFilesSync(exists: false);
  }

  group('setup', () {
    test('setup', () async {
      dir = join('.dart_tool', packageName, 'test', 'bin_setup');
      deleteBuiltFilesSync();
      await run(
        'dart run sqflite_common_ffi_web:setup --verbose --dir ${shellArgument(dir)}',
      );
      checkBuiltFilesSync();
    });

    test('setup --sqlite3mc', () async {
      dir = join('.dart_tool', packageName, 'test', 'bin_setup_sqlite3mc');
      var mcWasm = File(join(dir, sqlite3mcWasmFile));
      deleteBuiltFilesSync();
      deleteFileSync(mcWasm.path);

      await run(
        'dart run sqflite_common_ffi_web:setup --sqlite3mc --no-sqlite3-wasm '
        '--dir ${shellArgument(dir)}',
      );
      expect(mcWasm.existsSync(), isTrue);
      expect(File(join(dir, sqlite3WasmFile)).existsSync(), isFalse);

      // Fetched again by a setup without --sqlite3mc.
      var modified = mcWasm.lastModifiedSync();
      await run(
        'dart run sqflite_common_ffi_web:setup --dir ${shellArgument(dir)}',
      );
      checkBuiltFilesSync();
      expect(mcWasm.lastModifiedSync().isAfter(modified), isTrue);
    });
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('both wasm files come from the same release', () {
    var options = SqfliteWebSetupOptions();
    expect(options.sqlite3mc, isFalse);
    expect(
      options.sqlite3WasmUri.resolve(sqlite3mcWasmFile),
      options.sqlite3mcWasmUri,
    );
    expect(
      options.sqlite3WasmUri.pathSegments,
      contains(sqlite3WasmReleaseTag),
    );
  });
}
