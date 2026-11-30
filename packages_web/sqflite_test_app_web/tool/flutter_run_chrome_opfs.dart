import 'package:process_run/shell.dart';
import 'package:sqflite_common_ffi_web/setup.dart';

/// Runs the test app in Chrome with the databases stored in OPFS
/// (`lib/main_web_opfs.dart`), after building `web/sqflite_sw.js` from the
/// working tree (forced: the setup caches the worker per version).
///
/// Extra arguments go to `flutter run`, e.g.:
///
/// ```bash
/// dart run tool/flutter_run_chrome_opfs.dart --wasm
/// # OPFS is per origin, port included: a fixed port keeps the databases
/// dart run tool/flutter_run_chrome_opfs.dart --web-port 8080
/// ```
Future<void> main(List<String> arguments) async {
  await setupSqfliteWebBinaries(
    options: SqfliteWebSetupOptions(verbose: true, force: true),
  );
  await Shell().runExecutableArguments('flutter', [
    'run',
    '-d',
    'chrome',
    '-t',
    'lib/main_web_opfs.dart',
    ...arguments,
  ]);
}
