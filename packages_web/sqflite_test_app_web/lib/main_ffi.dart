import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:sqflite_example_common/database/database.dart';
import 'package:sqflite_example_common/main.dart';
import 'package:sqflite_test_app_web/database/database.dart';

Future<void> main() async {
  await mainFfi();
}

/// Run using ffi (io or web)
Future<void> mainFfi({
  bool? noWorker,
  bool? webBasicWorker,
  bool? webOpfs,
}) async {
  await initFfi(
    noWorker: noWorker,
    webBasicWorker: webBasicWorker,
    webOpfs: webOpfs,
  );
  await runFfi();
}

/// Init Ffi for io or web
///
/// if [noWorker] is true, no isolate is used on io and no web worker is used on the web.
/// if [webOpfs] is true, the databases are stored in OPFS on the web when the
/// browser supports it (IndexedDB otherwise).
Future<void> initFfi({
  bool? noWorker,
  bool? webBasicWorker,
  bool? webOpfs,
}) async {
  noWorker ??= false;
  // getDatabasesPath implementation is lame, use the default one
  // but we could also use path_provider
  //DatabaseFactory? original;
  // Save original for iOS & Android

  if (kIsWeb) {
    if (noWorker) {
      databaseFactoryOrNull = databaseFactoryFfiWebNoWebWorker;
    } else if (webOpfs ?? false) {
      if (await sqfliteFfiWebOpfsSupported()) {
        // ignore: avoid_print
        print('OPFS storage');
        databaseFactoryOrNull = databaseFactoryFfiWebOpfs;
      } else {
        // ignore: avoid_print
        print('OPFS not supported by this browser, IndexedDB storage');
        databaseFactoryOrNull = databaseFactoryFfiWeb;
      }
    } else {
      webBasicWorker ??= false;
      if (webBasicWorker) {
        databaseFactoryOrNull = databaseFactoryFfiWebBasicWebWorker;
      } else {
        // default (not supported on io
        databaseFactoryOrNull = databaseFactoryFfiWeb;
      }
    }
    // Platform handler for the example app
    platformHandler = platformHandlerWeb;
  } else {
    sqfliteFfiInit();
    if (noWorker) {
      databaseFactoryOrNull = databaseFactoryFfiNoIsolate;
    } else {
      databaseFactoryOrNull = databaseFactoryFfi;
    }
  }
  WidgetsFlutterBinding.ensureInitialized();
}

/// Run example app.
Future<void> runFfi() async {
  mainExampleApp();
}
