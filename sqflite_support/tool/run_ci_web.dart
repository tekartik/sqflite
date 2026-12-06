import 'package:dev_build/package.dart';
import 'package:path/path.dart';

Future main() async {
  for (var dir in [join('packages_web', 'sqflite_common_ffi_web')]) {
    await packageRunCi(join('..', dir));
  }
  // Browser tests only, against a worker built from the working tree by their
  // tool/dev_build_setup.dart: the vm tests of sqflite_common_ffi_web_test
  // create projects and run the setup of the published package.
  for (var dir in [
    join('packages_web', 'sqflite_common_ffi_web_test'),
    // sqlite3.wasm and sqlite3mc.wasm (encryption).
    join('packages_web', 'sqflite_common_ffi_web_sqlite3mc_test'),
  ]) {
    await packageRunCi(
      join('..', dir),
      options: PackageRunCiOptions(noVmTest: true),
    );
  }
}
