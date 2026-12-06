import 'setup_web_tests.dart';

/// Rebuilds the worker of the tests, after changing the worker code without
/// a version change of sqflite_common_ffi_web.
Future<void> main() async {
  await setupWebTests(force: true);
}
