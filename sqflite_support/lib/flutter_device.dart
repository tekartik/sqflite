import 'dart:convert';
import 'dart:io';

import 'package:process_run/shell.dart';

/// The env var giving the id of the device the test tools run on, for example
/// `emulator-5554`.
///
/// Read through process_run, so it can be set in the OS environment or in
/// the user environment (`ds env var set SQFLITE_TEST_DEVICE_ID <id>`,
/// `ds env var delete SQFLITE_TEST_DEVICE_ID`), which IDE runs see too.
const sqfliteTestDeviceIdEnvKey = 'SQFLITE_TEST_DEVICE_ID';

/// A supported device of `flutter devices --machine`.
class FlutterDeviceInfo {
  /// Id, the `-d` argument.
  final String id;

  /// Name.
  final String name;

  /// `android-arm64`, `android-x64`, `ios`, `darwin`, `linux-x64`,
  /// `windows-x64`, `web-javascript`...
  final String targetPlatform;

  /// True for an emulator or a simulator.
  final bool emulator;

  /// From a `flutter devices --machine` item.
  FlutterDeviceInfo.fromMap(Map map)
    : id = map['id'] as String,
      name = map['name'] as String,
      targetPlatform = map['targetPlatform'] as String,
      emulator = map['emulator'] == true;

  /// An Android or iOS device, emulator or simulator.
  bool get isMobile => targetPlatform.startsWith('android') || isIOS;

  /// An iOS device or simulator.
  bool get isIOS => targetPlatform == 'ios';

  @override
  String toString() =>
      '$name ($id, $targetPlatform${emulator ? ', emulator' : ''})';
}

/// The platform of the host, also its `flutter devices` id and its platform
/// folder: `linux`, `macos` or `windows`.
String get flutterHostPlatform => Platform.isMacOS
    ? 'macos'
    : Platform.isWindows
    ? 'windows'
    : 'linux';

/// Creates the missing platform folders of the flutter project in the current
/// directory (generated and git ignored in the test apps), `android`, `ios`,
/// `linux`, `macos`, `windows`, `web`.
Future<void> flutterCreatePlatforms(List<String> platforms) async {
  var missing = platforms
      .where((platform) => !Directory(platform).existsSync())
      .toList();
  if (missing.isNotEmpty) {
    await run(
      'flutter create --platforms ${missing.join(',')} --org com.tekartik'
      ' --empty .',
    );
  }
}

/// The supported devices of `flutter devices --machine`.
Future<List<FlutterDeviceInfo>> getFlutterDevices() async {
  var result = await run('flutter devices --machine', verbose: false);
  return (jsonDecode(result.outText) as List)
      .cast<Map>()
      .where((map) => map['isSupported'] != false)
      .map(FlutterDeviceInfo.fromMap)
      .toList();
}

/// The id of the device to run on:
/// - [sqfliteTestDeviceIdEnvKey] when set,
/// - the only connected device accepted by [where] (by default a phone, an
///   emulator or a simulator),
/// - otherwise the one picked in the list printed (read from stdin, which
///   works in a terminal and in an IDE run console).
Future<String> selectFlutterDeviceId({
  bool Function(FlutterDeviceInfo device)? where,
}) async {
  var envDeviceId = ShellEnvironment().vars[sqfliteTestDeviceIdEnvKey];
  if (envDeviceId != null && envDeviceId.isNotEmpty) {
    stdout.writeln('Device $envDeviceId (from $sqfliteTestDeviceIdEnvKey)');
    return envDeviceId;
  }
  where ??= (device) => device.isMobile;
  var devices = (await getFlutterDevices()).where(where).toList();
  if (devices.isEmpty) {
    throw StateError(
      'No device found: start an emulator (flutter emulators --launch <id>)'
      ' or a simulator, or set $sqfliteTestDeviceIdEnvKey',
    );
  }
  if (devices.length == 1) {
    stdout.writeln('Device ${devices.first}');
    return devices.first.id;
  }
  for (var i = 0; i < devices.length; i++) {
    stdout.writeln('${i + 1}: ${devices[i]}');
  }
  while (true) {
    stdout.write('Device [1-${devices.length}]: ');
    var line = stdin.readLineSync();
    if (line == null) {
      throw StateError('No device picked, set $sqfliteTestDeviceIdEnvKey');
    }
    var index = int.tryParse(line.trim());
    if (index != null && index >= 1 && index <= devices.length) {
      var id = devices[index - 1].id;
      stdout.writeln(
        'Not to be asked again: ds env var set $sqfliteTestDeviceIdEnvKey $id',
      );
      return id;
    }
  }
}

/// An iOS simulator of `xcrun simctl list devices available --json`.
class IosSimulatorInfo {
  /// Udid, also its `flutter devices` id.
  final String udid;

  /// Name (`iPhone 16`).
  final String name;

  /// The iOS version of its runtime (`[18, 2]`).
  final List<int> iosVersion;

  /// True when booted.
  final bool booted;

  /// An iOS simulator.
  IosSimulatorInfo({
    required this.udid,
    required this.name,
    required this.iosVersion,
    required this.booted,
  });

  /// An iPhone simulator.
  bool get isIPhone => name.startsWith('iPhone');

  @override
  String toString() =>
      '$name (iOS ${iosVersion.join('.')}, $udid${booted ? ', booted' : ''})';
}

final _iosRuntimeRegExp = RegExp(r'SimRuntime\.iOS-([\d-]+)$');

/// The available iOS simulators of the json of `xcrun simctl list devices
/// available --json` (the other runtimes, watchOS, tvOS... are left out).
List<IosSimulatorInfo> iosSimulatorsFromSimctlJson(Map json) {
  var simulators = <IosSimulatorInfo>[];
  var devicesByRuntime = (json['devices'] as Map?) ?? const {};
  for (var entry in devicesByRuntime.entries) {
    var match = _iosRuntimeRegExp.firstMatch(entry.key as String);
    if (match == null) {
      continue;
    }
    var iosVersion = match.group(1)!.split('-').map(int.parse).toList();
    for (var device in (entry.value as List).cast<Map>()) {
      if (device['isAvailable'] == false) {
        continue;
      }
      simulators.add(
        IosSimulatorInfo(
          udid: device['udid'] as String,
          name: device['name'] as String,
          iosVersion: iosVersion,
          booted: device['state'] == 'Booted',
        ),
      );
    }
  }
  return simulators;
}

int _compareVersions(List<int> a, List<int> b) {
  for (var i = 0; i < a.length && i < b.length; i++) {
    var diff = a[i] - b[i];
    if (diff != 0) {
      return diff;
    }
  }
  return a.length - b.length;
}

/// The iPhone simulator to run on: the first booted one, otherwise the first
/// one of the latest iOS runtime. Null when there is no iPhone simulator.
IosSimulatorInfo? iosSimulatorPick(List<IosSimulatorInfo> simulators) {
  var iPhones = simulators.where((simulator) => simulator.isIPhone).toList();
  for (var simulator in iPhones) {
    if (simulator.booted) {
      return simulator;
    }
  }
  IosSimulatorInfo? latest;
  for (var simulator in iPhones) {
    if (latest == null ||
        _compareVersions(simulator.iosVersion, latest.iosVersion) > 0) {
      latest = simulator;
    }
  }
  return latest;
}

/// Boots the iPhone simulator of [iosSimulatorPick] (macOS only, Xcode
/// installed) and waits until it is ready: its udid, the `flutter devices` id
/// to run on (a fresh CI machine has none booted).
Future<String> iosSimulatorBoot() async {
  var result = await run(
    'xcrun simctl list devices available --json',
    verbose: false,
  );
  var simulators = iosSimulatorsFromSimctlJson(
    jsonDecode(result.outText) as Map,
  );
  var simulator = iosSimulatorPick(simulators);
  if (simulator == null) {
    throw StateError(
      'No iPhone simulator found: add one in Xcode (Window > Devices and'
      ' Simulators) or with xcrun simctl create',
    );
  }
  stdout.writeln('Simulator $simulator');
  if (!simulator.booted) {
    // Boots it (-b) and waits until it is ready.
    await run('xcrun simctl bootstatus ${simulator.udid} -b');
  }
  return simulator.udid;
}
