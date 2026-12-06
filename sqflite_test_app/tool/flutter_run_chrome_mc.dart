import 'package:process_run/shell_run.dart';

/// Runs lib/main_mc_web.dart in Chrome (debug): sqlite3mc.wasm, encrypted
/// databases (dart run tool/setup_web.dart first).
///
/// dart run tool/flutter_run_chrome_mc.dart
Future<void> main(List<String> arguments) async {
  final shell = Shell();

  await shell.run('''
flutter run -d chrome -t lib/main_mc_web.dart
''');
}
