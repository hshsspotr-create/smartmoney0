// فحوص FE-01 المعمارية وفحوص إعداد المنصتين. تُشغَّل من `app/tool/ci.sh`، أو:
//
//   (cd app/tool && dart run bin/check_architecture.dart [مسار-app])
//
// تخرج بالرمز 1 عند أي مخالفة.

import 'dart:io';

import 'package:hassalati_tool/app_root.dart';
import 'package:hassalati_tool/hassalati_checks.dart';

Future<void> main(List<String> args) async {
  final appRoot = resolveAppRoot(args);
  if (!File('${appRoot.path}/pubspec.yaml').existsSync()) {
    stderr.writeln('مجلد التطبيق غير صحيح: ${appRoot.path}');
    exit(2);
  }
  final violations = <Violation>[
    ...await runAllArchitectureChecksWithTypes(appRoot),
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
