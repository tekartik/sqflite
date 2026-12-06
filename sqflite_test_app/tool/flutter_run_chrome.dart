import 'package:process_run/shell_run.dart';

/// Runs the app in Chrome (debug).
///
/// dart run tool/flutter_run_chrome.dart
Future<void> main(List<String> arguments) async {
  final shell = Shell();

  await shell.run('''
flutter run -d chrome
''');
}
