import 'dart:async';
import 'dart:io';

import 'package:dev_build/shell.dart';
import 'package:sqflite_support/flutter_device.dart';

import 'flutter_create.dart';

/// A run of the tests that does not end in this time is killed.
///
/// On the CI, `flutter test` sometimes printed nothing after the Xcode build
/// until the job limit (45 min), while a run takes 6 min, the build included.
const testsTimeout = Duration(minutes: 15);

/// Runs integration_test/sqflite_plugin_test.dart on an iPhone simulator
/// (macOS only): the one booted, otherwise the first iPhone of the latest iOS
/// runtime, booted first (what the CI does on a fresh machine).
///
/// A run stuck for [testsTimeout] is killed and run again once, verbose (-v),
/// to see where it waits. A failed test fails at once.
///
/// `-v` (`--verbose`): the first run is verbose too (the CI, to see where the
/// stuck runs wait).
Future<void> main(List<String> arguments) async {
  var verbose = arguments.contains('-v') || arguments.contains('--verbose');
  await flutterCreate();
  var udid = await iosSimulatorBoot();
  var command = 'flutter test integration_test -d $udid';
  if (await runOrTimeout(verbose ? '$command -v' : command)) {
    return;
  }
  stderr.writeln(
    'flutter test did not end in ${testsTimeout.inMinutes} min, killed; '
    'running it again with -v',
  );
  if (await runOrTimeout('$command -v')) {
    return;
  }
  stderr.writeln(
    'flutter test -v did not end in ${testsTimeout.inMinutes} min, killed',
  );
  exit(1);
}

/// Runs [command], false when killed after [timeout].
Future<bool> runOrTimeout(
  String command, {
  Duration timeout = testsTimeout,
}) async {
  var shell = Shell();
  var timedOut = false;
  var timer = Timer(timeout, () {
    timedOut = true;
    shell.kill();
  });
  try {
    await shell.run(command);
    return true;
  } on ShellException catch (_) {
    if (timedOut) {
      return false;
    }
    rethrow;
  } finally {
    timer.cancel();
  }
}
