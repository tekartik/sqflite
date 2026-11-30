import 'package:dev_build/package.dart';
import 'package:path/path.dart';

Future main() async {
  for (var dir in [join('packages_web', 'sqflite_common_ffi_web')]) {
    await packageRunCi(join('..', dir));
  }
  // Browser tests only, against a worker built from the working tree by its
  // tool/dev_build_setup.dart: its vm tests create projects and run the
  // setup of the published package.
  await packageRunCi(
    join('..', 'packages_web', 'sqflite_common_ffi_web_test'),
    options: PackageRunCiOptions(noVmTest: true),
  );
}
