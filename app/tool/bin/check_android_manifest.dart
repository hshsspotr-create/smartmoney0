// فحص الـ manifest المدمج بعد بناء Android release (ف4، ف5، ADR-001 س9، ت2):
//
//   (cd app/tool && dart run bin/check_android_manifest.dart [مسار-app] [مسار-manifest])
//
// يُشغَّل بعد `flutter build appbundle --release`، لأن الـ manifest المدمج
// يشمل ما تضيفه المكتبات (مثل AD_ID) ولا يُرى في ملف المصدر.

import 'dart:io';

import 'package:hassalati_tool/app_root.dart';
import 'package:hassalati_tool/hassalati_checks.dart';

void main(List<String> args) {
  final appRoot = resolveAppRoot(args);
  final File? manifest = args.length > 1
      ? File(args[1])
      : findMergedReleaseManifest(appRoot);
  if (manifest == null || !manifest.existsSync()) {
    stderr.writeln(
      'لم يُعثر على الـ manifest المدمج لبناء release. ابنِ أولاً '
      '(tool/build_android_release.sh) أو مرّر المسار.',
    );
    exit(2);
  }
  final violations = checkMergedManifest(manifest.readAsStringSync());
  if (violations.isEmpty) {
    stdout.writeln('OK: ${manifest.path}');
    return;
  }
  for (final v in violations) {
    stderr.writeln(v);
  }
  exit(1);
}
