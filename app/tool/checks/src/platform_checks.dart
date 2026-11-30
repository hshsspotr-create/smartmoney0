// فحوص إعداد المنصتين لـ FE-01:
//  - Android: minSdk 26، والأذونات، وإزالة AD_ID، والنسخ الاحتياطي، والرجوع التنبئي.
//  - iOS: IPHONEOS_DEPLOYMENT_TARGET = 15.0 في كل الإعدادات، ولا UIBackgroundModes.
//
// تعمل على ملفات المصدر دائماً، وعلى الـ manifest المدمج بعد بناء Android
// (`check_android_manifest.dart --merged`). التحليل بتعابير نمطية لأن الملفات
// مولّدة بصيغة ثابتة، حتى لا نضيف حزمة XML تحتاج مراجعة تبعيات.

import 'dart:io';

import 'architecture_checks.dart' show Violation;

const int requiredMinSdk = 26;
const String requiredIosTarget = '15.0';

/// الأذونات المسموحة في الـ manifest المدمج (ف4، ADR-000 البند 6).
const Set<String> allowedAndroidPermissions = <String>{
  'android.permission.INTERNET',
  'android.permission.ACCESS_NETWORK_STATE',
};

const String adIdPermission = 'com.google.android.gms.permission.AD_ID';

/// نطاقات النسخ الاحتياطي التي يجب استثناؤها كلها (ف5).
const List<String> backupDomains = <String>[
  'root',
  'file',
  'database',
  'sharedpref',
  'external',
  'device_root',
  'device_file',
  'device_database',
  'device_sharedpref',
];

final RegExp _usesPermission = RegExp(
  r'<uses-permission(?:-sdk-23)?\b([^>]*)>',
  dotAll: true,
);
final RegExp _nameAttr = RegExp(r'android:name\s*=\s*"([^"]+)"');

String? _attr(String tagBody, String attr) {
  final m = RegExp('$attr\\s*=\\s*"([^"]*)"').firstMatch(tagBody);
  return m?.group(1);
}

String? _applicationTag(String manifest) {
  final m = RegExp(
    r'<application\b([^>]*)>',
    dotAll: true,
  ).firstMatch(manifest);
  return m?.group(1);
}

List<Violation> _checkApplicationAttributes(String manifest, String label) {
  final v = <Violation>[];
  final app = _applicationTag(manifest);
  if (app == null) {
    return <Violation>[
      Violation('android-manifest', '$label: لا يوجد <application>'),
    ];
  }
  void expect(String attr, bool Function(String? value) ok, String want) {
    final value = _attr(app, attr);
    if (!ok(value)) {
      v.add(
        Violation(
          'android-manifest',
          '$label: $attr = ${value ?? '(غير موجود)'}، المطلوب $want',
        ),
      );
    }
  }

  expect('android:allowBackup', (x) => x == 'false', '"false" (ف5)');
  expect('android:fullBackupContent', (x) => x == 'false', '"false" (ف5)');
  expect(
    'android:dataExtractionRules',
    (x) => x != null && x.startsWith('@xml/'),
    'مورد @xml/ يستثني كل شيء (ف5)',
  );
  expect(
    'android:enableOnBackInvokedCallback',
    (x) => x == 'true',
    '"true" (ADR-001 س9)',
  );
  return v;
}

List<String> declaredPermissions(
  String manifest, {
  bool includeRemoved = false,
}) {
  final result = <String>[];
  for (final m in _usesPermission.allMatches(manifest)) {
    final body = m.group(1)!;
    final name = _nameAttr.firstMatch(body)?.group(1);
    if (name == null) continue;
    final removed = RegExp(r'tools:node\s*=\s*"remove"').hasMatch(body);
    if (removed && !includeRemoved) continue;
    result.add(name);
  }
  return result;
}

/// الـ manifest المصدر `android/app/src/main/AndroidManifest.xml`.
List<Violation> checkSourceManifest(String manifest) {
  final v = <Violation>[
    ..._checkApplicationAttributes(manifest, 'main manifest'),
  ];
  final adIdRemoved = _usesPermission.allMatches(manifest).any((m) {
    final body = m.group(1)!;
    return _nameAttr.firstMatch(body)?.group(1) == adIdPermission &&
        RegExp(r'tools:node\s*=\s*"remove"').hasMatch(body);
  });
  if (!adIdRemoved) {
    v.add(
      const Violation(
        'android-manifest',
        'main manifest: لا يوجد <uses-permission android:name="$adIdPermission" '
            'tools:node="remove"/> (ف4)',
      ),
    );
  }
  if (!manifest.contains('xmlns:tools="http://schemas.android.com/tools"')) {
    v.add(
      const Violation(
        'android-manifest',
        'main manifest: نطاق xmlns:tools غير معرّف',
      ),
    );
  }
  for (final p in declaredPermissions(manifest)) {
    if (!allowedAndroidPermissions.contains(p)) {
      v.add(Violation('android-manifest', 'main manifest: إذن غير مسموح $p'));
    }
  }
  return v;
}

/// الـ manifest المدمج بعد البناء (يشمل ما تضيفه المكتبات).
List<Violation> checkMergedManifest(String manifest) {
  final v = <Violation>[
    ..._checkApplicationAttributes(manifest, 'merged manifest'),
  ];
  for (final p in declaredPermissions(manifest)) {
    if (!allowedAndroidPermissions.contains(p)) {
      v.add(
        Violation(
          'android-manifest',
          'merged manifest: إذن غير مسموح $p (المسموح INTERNET وACCESS_NETWORK_STATE فقط، ف4)',
        ),
      );
    }
  }
  if (manifest.contains(adIdPermission)) {
    v.add(
      const Violation(
        'android-manifest',
        'merged manifest: AD_ID ما زال موجوداً (ف4)',
      ),
    );
  }
  final minSdk = RegExp(r'android:minSdkVersion\s*=\s*"(\d+)"')
      .firstMatch(manifest);
  if (minSdk == null || int.parse(minSdk.group(1)!) != requiredMinSdk) {
    v.add(
      Violation(
        'android-manifest',
        'merged manifest: minSdkVersion = ${minSdk?.group(1) ?? '(غير موجود)'}، المطلوب $requiredMinSdk',
      ),
    );
  }
  return v;
}

/// `res/xml/data_extraction_rules.xml`: يجب أن يستثني كل النطاقات في
/// cloud-backup وdevice-transfer معاً.
List<Violation> checkDataExtractionRules(String xml) {
  final v = <Violation>[];
  for (final section in <String>['cloud-backup', 'device-transfer']) {
    final m = RegExp(
      '<$section\\b[^>]*>(.*?)</$section>',
      dotAll: true,
    ).firstMatch(xml);
    if (m == null) {
      v.add(Violation('backup-rules', 'لا يوجد قسم <$section> (ف5)'));
      continue;
    }
    final body = m.group(1)!;
    if (RegExp(r'<include\b').hasMatch(body)) {
      v.add(
        Violation(
          'backup-rules',
          '<$section> فيه <include>، والمطلوب استثناء كل شيء',
        ),
      );
    }
    for (final domain in backupDomains) {
      final ok = RegExp('<exclude\\b[^>]*domain="$domain"[^>]*path="\\."')
          .hasMatch(body);
      if (!ok) {
        v.add(
          Violation(
            'backup-rules',
            '<$section> لا يستثني النطاق $domain كاملاً',
          ),
        );
      }
    }
  }
  return v;
}

/// `android/app/build.gradle.kts`: minSdk 26 صراحة، وR8 وتقليص الموارد في release.
List<Violation> checkAndroidGradle(String gradle) {
  final v = <Violation>[];
  final minSdk = RegExp(r'minSdk\s*=\s*(\S+)').firstMatch(gradle)?.group(1);
  if (minSdk != '$requiredMinSdk') {
    v.add(
      Violation(
        'android-gradle',
        'minSdk = ${minSdk ?? '(غير موجود)'}، المطلوب $requiredMinSdk صراحة (ADR-001 س13)',
      ),
    );
  }
  final body = _blockBody(gradle, RegExp(r'buildTypes\s*\{')) ?? '';
  final releaseBody = _blockBody(body, RegExp(r'\brelease\s*\{')) ?? '';
  if (!RegExp(r'isMinifyEnabled\s*=\s*true').hasMatch(releaseBody)) {
    v.add(
      const Violation(
        'android-gradle',
        'release: isMinifyEnabled = true مفقود (R8)',
      ),
    );
  }
  if (!RegExp(r'isShrinkResources\s*=\s*true').hasMatch(releaseBody)) {
    v.add(
      const Violation(
        'android-gradle',
        'release: isShrinkResources = true مفقود',
      ),
    );
  }
  return v;
}

/// محتوى أول كتلة `{...}` تبدأ بـ [start]، مع موازنة الأقواس.
String? _blockBody(String text, RegExp start) {
  final m = start.firstMatch(text);
  if (m == null) return null;
  var depth = 1;
  for (var i = m.end; i < text.length; i++) {
    final c = text[i];
    if (c == '{') depth++;
    if (c == '}') {
      depth--;
      if (depth == 0) return text.substring(m.end, i);
    }
  }
  return null;
}

List<Violation> checkIosProject(String pbxproj, String infoPlist) {
  final v = <Violation>[];
  final targets = RegExp(r'IPHONEOS_DEPLOYMENT_TARGET = ([^;]+);')
      .allMatches(pbxproj)
      .map((m) => m.group(1)!.trim())
      .toList();
  if (targets.isEmpty) {
    v.add(const Violation('ios-project', 'لا يوجد IPHONEOS_DEPLOYMENT_TARGET'));
  }
  for (final t in targets) {
    if (t != requiredIosTarget) {
      v.add(
        Violation(
          'ios-project',
          'IPHONEOS_DEPLOYMENT_TARGET = $t، المطلوب $requiredIosTarget',
        ),
      );
    }
  }
  if (infoPlist.contains('UIBackgroundModes')) {
    v.add(
      const Violation(
        'ios-project',
        'Info.plist يحتوي UIBackgroundModes (ADR-001 س7)',
      ),
    );
  }
  return v;
}

/// كل فحوص المصدر (لا تحتاج بناءً).
List<Violation> runSourcePlatformChecks(Directory appRoot) {
  String read(String rel) => File('${appRoot.path}/$rel').readAsStringSync();
  return <Violation>[
    ...checkSourceManifest(read('android/app/src/main/AndroidManifest.xml')),
    ...checkDataExtractionRules(
      read('android/app/src/main/res/xml/data_extraction_rules.xml'),
    ),
    ...checkAndroidGradle(read('android/app/build.gradle.kts')),
    ...checkIosProject(
      read('ios/Runner.xcodeproj/project.pbxproj'),
      read('ios/Runner/Info.plist'),
    ),
  ];
}

/// يبحث عن الـ manifest المدمج لبناء release تحت `build/`.
File? findMergedReleaseManifest(Directory appRoot) {
  final dir = Directory('${appRoot.path}/build/app/intermediates');
  if (!dir.existsSync()) return null;
  final candidates =
      dir.listSync(recursive: true, followLinks: false).whereType<File>().where(
          (f) {
            final p = f.path.replaceAll(r'\', '/');
            return p.endsWith('/AndroidManifest.xml') &&
                p.contains('merged_manifest') &&
                p.contains('/release/');
          },
        ).toList()
        ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
  return candidates.isEmpty ? null : candidates.first;
}
