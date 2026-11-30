// فحوص FE-01 المعمارية. تُشغَّل في CI من مجلد app/:
//
//   dart run tool/checks/check_architecture.dart
//
// تخرج بالرمز 1 عند أي مخالفة. التفاصيل في tool/checks/src/.

import 'dart:io';

import 'src/architecture_checks.dart';
import 'src/platform_checks.dart';

void main(List<String> args) {
  final appRoot = Directory(
    args.isNotEmpty ? args.first : Directory.current.path,
  );
  if (!File('${appRoot.path}/pubspec.yaml').existsSync()) {
    stderr.writeln('شغّل الفحص من مجلد app/ أو مرّر مساره.');
    exit(2);
  }
  final violations = <Violation>[
    ...runAllArchitectureChecks(appRoot),
    ...runSourcePlatformChecks(appRoot),
  ];
  if (violations.isEmpty) {
    stdout.writeln('OK: لا مخالفات معمارية.');
    return;
  }
  for (final v in violations) {
    stderr.writeln(v);
  }
  stderr.writeln('${violations.length} مخالفة.');
  exit(1);
}
