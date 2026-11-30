// فحص الـ manifest المدمج بعد بناء Android release (ف4، ف5، ADR-001 س9، ت2):
//
//   (cd app/tool && dart run bin/check_android_manifest.dart [مسار-app] [مسار-manifest [applicationId]])
//
// دون مسار صريح يفحص كل manifest مدمج نهائي لكل نسخة بناء، مع applicationId الفعلي.
//
// يُشغَّل بعد `flutter build appbundle --release`، لأن الـ manifest المدمج
// يشمل ما تضيفه المكتبات (مثل AD_ID) ولا يُرى في ملف المصدر.

import 'dart:io';

import 'package:hassalati_tool/app_root.dart';
import 'package:hassalati_tool/hassalati_checks.dart';

void main(List<String> args) {
  final appRoot = resolveAppRoot(args);
  final List<Violation> violations;
  if (args.length > 1) {
    // مسار صريح: applicationId من الوسيط الثالث، وإلا من سمة package.
    violations = checkMergedManifest(
      File(args[1]).readAsStringSync(),
      applicationId: args.length > 2 ? args[2] : null,
    );
  } else {
    violations = checkAllMergedManifests(appRoot);
  }
  if (violations.isEmpty) {
    for (final m in findMergedManifests(appRoot)) {
      stdout.writeln('OK: ${m.variant} (${m.applicationId}) ${m.file.path}');
    }
    if (args.length > 1) stdout.writeln('OK: ${args[1]}');
    return;
  }
  for (final v in violations) {
    stderr.writeln(v);
  }
  exit(1);
}
