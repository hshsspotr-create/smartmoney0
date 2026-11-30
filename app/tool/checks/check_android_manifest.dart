// فحص الـ manifest المدمج بعد بناء Android release (ف4، ف5، ADR-001 س9):
//
//   dart run tool/checks/check_android_manifest.dart            # يبحث في build/
//   dart run tool/checks/check_android_manifest.dart <path.xml>  # مسار صريح
//
// يُشغَّل بعد `flutter build appbundle --release`، لأن الـ manifest المدمج
// يشمل ما تضيفه المكتبات (مثل AD_ID) ولا يُرى في ملف المصدر.

import 'dart:io';

import 'src/platform_checks.dart';

void main(List<String> args) {
  final appRoot = Directory.current;
  final File? manifest = args.isNotEmpty
      ? File(args.first)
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
