import 'package:sqflite_support/flutter_device.dart';
import 'package:test/test.dart';

/// Part of `xcrun simctl list devices available --json`.
final _simctlJson = {
  'devices': {
    'com.apple.CoreSimulator.SimRuntime.watchOS-11-2': [
      {
        'udid': 'W1',
        'name': 'Apple Watch Series 10 (46mm)',
        'state': 'Shutdown',
        'isAvailable': true,
      },
    ],
    'com.apple.CoreSimulator.SimRuntime.iOS-17-5': [
      {
        'udid': 'A1',
        'name': 'iPhone 15',
        'state': 'Shutdown',
        'isAvailable': true,
      },
    ],
    'com.apple.CoreSimulator.SimRuntime.iOS-18-2': [
      {
        'udid': 'B1',
        'name': 'iPad Pro 13-inch (M4)',
        'state': 'Shutdown',
        'isAvailable': true,
      },
      {
        'udid': 'B2',
        'name': 'iPhone 16 Pro',
        'state': 'Shutdown',
        'isAvailable': true,
      },
      {
        'udid': 'B3',
        'name': 'iPhone 16',
        'state': 'Shutdown',
        'isAvailable': true,
      },
    ],
    'com.apple.CoreSimulator.SimRuntime.iOS-18-10': [
      {
        'udid': 'C1',
        'name': 'iPhone 16e',
        'state': 'Shutdown',
        'isAvailable': false,
      },
    ],
  },
};

void main() {
  test('iosSimulatorsFromSimctlJson', () {
    var simulators = iosSimulatorsFromSimctlJson(_simctlJson);
    expect(simulators.map((simulator) => simulator.udid), [
      'A1',
      'B1',
      'B2',
      'B3',
    ]);
    expect(simulators.first.iosVersion, [17, 5]);
    expect(simulators[1].isIPhone, isFalse);
    expect(simulators[2].isIPhone, isTrue);
    expect(iosSimulatorsFromSimctlJson({}), isEmpty);
  });
  test('iosSimulatorPick', () {
    var simulators = iosSimulatorsFromSimctlJson(_simctlJson);
    // The first iPhone of the latest iOS runtime.
    expect(iosSimulatorPick(simulators)!.udid, 'B2');
    // A booted iPhone first, whatever its runtime.
    var booted = IosSimulatorInfo(
      udid: 'D1',
      name: 'iPhone 14',
      iosVersion: [16, 4],
      booted: true,
    );
    expect(iosSimulatorPick([...simulators, booted])!.udid, 'D1');
    // iOS 18.10 after 18.2.
    var newer = IosSimulatorInfo(
      udid: 'E1',
      name: 'iPhone 17',
      iosVersion: [18, 10],
      booted: false,
    );
    expect(iosSimulatorPick([...simulators, newer])!.udid, 'E1');
    expect(iosSimulatorPick(simulators.sublist(1, 2)), isNull);
    expect(iosSimulatorPick([]), isNull);
  });
}
