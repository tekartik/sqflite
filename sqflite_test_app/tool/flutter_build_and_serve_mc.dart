import 'package:dev_build/build_support.dart';
import 'package:path/path.dart';
import 'package:process_run/shell.dart';

/// Builds lib/main_mc_web.dart (release) and serves it on
/// http://localhost:8080: sqlite3mc.wasm, encrypted databases
/// (dart run tool/setup_web.dart first).
Future<void> main() async {
  await checkAndActivatePackage('dhttpd');
  var shell = Shell();
  await shell.run('''
      flutter build web -t lib/main_mc_web.dart''');
  shell = shell.cd(join('build', 'web'));
  // ignore: avoid_print
  print('http://localhost:8080');

  await shell.run(
    'dart pub global run dhttpd:dhttpd . --headers=Cross-Origin-Embedder-Policy=credentialless;Cross-Origin-Opener-Policy=same-origin',
  );
}
