import 'package:dev_build/shell.dart';
import 'package:sqflite_support/flutter_device.dart';

import 'flutter_create.dart';

/// Runs integration_test/sqflite_plugin_test.dart on an iPhone simulator
/// (macOS only): the one booted, otherwise the first iPhone of the latest iOS
/// runtime, booted first (what the CI does on a fresh machine).
Future<void> main() async {
  await flutterCreate();
  var udid = await iosSimulatorBoot();
  await run('flutter test integration_test -d $udid');
}
