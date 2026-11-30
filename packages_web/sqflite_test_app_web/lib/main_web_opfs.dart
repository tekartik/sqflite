import 'package:flutter/foundation.dart';

import 'main_ffi.dart';

/// The test app on the web with the databases stored in OPFS
/// (`databaseFactoryFfiWebOpfs`), when the browser supports it.
void main() {
  if (kIsWeb) {
    // sqliteFfiWebDebugWebWorker = true;
    // ignore: avoid_print
    print('running on the web, OPFS');
  }
  mainFfi(webOpfs: true);
}
