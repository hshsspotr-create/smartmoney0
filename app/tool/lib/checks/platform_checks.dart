// فحوص إعداد المنصتين لـ FE-01:
//  - Android: minSdk 26، والأذونات، وإزالة AD_ID، والنسخ الاحتياطي، والرجوع التنبئي،
//    وتعطيل حفظ حالة الاستعادة في MainActivity (م2)، ورفض توقيع debug الصامت (م3).
//  - iOS: الهدف 15.0، ولا UIBackgroundModes، ولا restorationIdentifier (م2)،
//    وPrivacyInfo.xcprivacy دون تتبع (ت9).
//
// تُزال تعليقات XML وKotlin قبل المطابقة (ت1). التحليل بتعابير نمطية لأن الملفات
// مولّدة بصيغة ثابتة، حتى لا نضيف حزمة XML تحتاج مراجعة تبعيات.

import 'dart:io';

import 'architecture_checks.dart' show Violation;
import 'dart_sources.dart' show stripCStyleComments, stripXmlComments;

const int requiredMinSdk = 26;
const String requiredIosTarget = '15.0';

/// الأذونات المسموحة في الـ manifest المدمج (ف4، ADR-000 البند 6).
const Set<String> allowedAndroidPermissions = <String>{
  'android.permission.INTERNET',
  'android.permission.ACCESS_NETWORK_STATE',
};

const String adIdPermission = 'com.google.android.gms.permission.AD_ID';

/// المكوّنات المسموحة في الـ manifest المدمج (ت2). أي `<service>` أو
/// `<receiver>` أو `<provider>` أو `<activity>` آخر تضيفه مكتبة يُرفض حتى يُراجع.
/// القائمة أولية: تُراجع عند أول بناء حقيقي (لم يُبنَ بعد في FE-01).
const Set<String> allowedAndroidComponents = <String>{
  'org.smartmoney.hassalati.MainActivity',
  '.MainActivity',
  'androidx.startup.InitializationProvider',
  'androidx.profileinstaller.ProfileInstallReceiver',
};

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
final RegExp _toolsRemove = RegExp(r'tools:node\s*=\s*"remove"');

String? _attr(String tagBody, String attr) =>
    RegExp('$attr\\s*=\\s*"([^"]*)"').firstMatch(tagBody)?.group(1);

String? _applicationTag(String manifest) => RegExp(
  r'<application\b([^>]*)>',
  dotAll: true,
).firstMatch(manifest)?.group(1);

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
  final code = stripXmlComments(manifest);
  final result = <String>[];
  for (final m in _usesPermission.allMatches(code)) {
    final body = m.group(1)!;
    final name = _nameAttr.firstMatch(body)?.group(1);
    if (name == null) continue;
    if (_toolsRemove.hasMatch(body) && !includeRemoved) continue;
    result.add(name);
  }
  return result;
}

/// الـ manifest المصدر `android/app/src/main/AndroidManifest.xml`.
List<Violation> checkSourceManifest(String manifestWithComments) {
  final manifest = stripXmlComments(manifestWithComments);
  final v = <Violation>[
    ..._checkApplicationAttributes(manifest, 'main manifest'),
  ];
  final adIdRemoved = _usesPermission.allMatches(manifest).any((m) {
    final body = m.group(1)!;
    return _nameAttr.firstMatch(body)?.group(1) == adIdPermission &&
        _toolsRemove.hasMatch(body);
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
List<Violation> checkMergedManifest(String manifestWithComments) {
  final manifest = stripXmlComments(manifestWithComments);
  final v = <Violation>[
    ..._checkApplicationAttributes(manifest, 'merged manifest'),
  ];
  final internal = appInternalSignaturePermission(manifest);
  for (final p in declaredPermissions(manifest)) {
    if (!allowedAndroidPermissions.contains(p) && p != internal) {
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
  final component = RegExp(
    r'<(activity|activity-alias|service|receiver|provider)\b([^>]*)>',
    dotAll: true,
  );
  for (final m in component.allMatches(manifest)) {
    final name = _nameAttr.firstMatch(m.group(2)!)?.group(1);
    if (name != null && !allowedAndroidComponents.contains(name)) {
      v.add(
        Violation(
          'android-manifest',
          'merged manifest: <${m.group(1)}> غير مراجَع $name (ت2: أي مكوّن تضيفه مكتبة يحتاج مراجعة)',
        ),
      );
    }
  }
  return v;
}

/// إذن داخلي يضيفه androidx.core (1.9+) لكل تطبيق: `<package>.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`.
/// يُعرَّف في التطبيق نفسه بمستوى `signature`، فلا يمنح أي وصول لبيانات أو أجهزة، وإنما
/// يحمي المستقبِلات الديناميكية غير المُصدَّرة على Android 8-12 (ContextCompat.registerReceiver).
/// يُقبل فقط إن كان معرَّفاً في الـ manifest نفسه باسم الحزمة وبمستوى signature.
/// ظهر في أول بناء حقيقي (FE-01)، ويُبلَّغ tech-lead وprivacy-officer لتوثيقه مع ف4.
String? appInternalSignaturePermission(String manifest) {
  final pkg = RegExp(
    r'<manifest\b[^>]*\bpackage="([^"]+)"',
    dotAll: true,
  ).firstMatch(manifest)?.group(1);
  if (pkg == null) return null;
  final name = '$pkg.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION';
  final declared = RegExp(r'<permission\b([^>]*)>', dotAll: true)
      .allMatches(manifest)
      .any((m) {
        final body = m.group(1)!;
        return _nameAttr.firstMatch(body)?.group(1) == name &&
            _attr(body, 'android:protectionLevel') == 'signature';
      });
  return declared ? name : null;
}

/// `res/xml/data_extraction_rules.xml`: يجب أن يستثني كل النطاقات في
/// cloud-backup وdevice-transfer معاً.
List<Violation> checkDataExtractionRules(String xmlWithComments) {
  final xml = stripXmlComments(xmlWithComments);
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

/// `android/app/build.gradle.kts`: minSdk 26 صراحة، وR8 وتقليص الموارد في release،
/// ورفض توقيع debug دون علم صريح (م3).
List<Violation> checkAndroidGradle(String gradleWithComments) {
  final gradle = stripCStyleComments(gradleWithComments);
  final v = <Violation>[];
  final minSdks = RegExp(r'\bminSdk\s*=\s*(\S+)')
      .allMatches(gradle)
      .map((m) => m.group(1))
      .toList();
  if (minSdks.length != 1 || minSdks.single != '$requiredMinSdk') {
    v.add(
      Violation(
        'android-gradle',
        'minSdk = ${minSdks.isEmpty ? '(غير موجود)' : minSdks.join('، ')}، '
            'المطلوب $requiredMinSdk صراحة ومرة واحدة (ADR-001 س13)',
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
  if (!RegExp(r'System\.getenv\("HASSALATI_ALLOW_DEBUG_SIGNING"\)')
          .hasMatch(gradle) ||
      !RegExp(r'throw\s+GradleException\(').hasMatch(gradle)) {
    v.add(
      const Violation(
        'android-gradle',
        'لا حارس يرفض توقيع release بمفتاح debug دون HASSALATI_ALLOW_DEBUG_SIGNING=1 (م3)',
      ),
    );
  }
  return v;
}

/// `MainActivity.kt`: لا يحفظ المحرك حالة الاستعادة في onSaveInstanceState (م2، ف1).
List<Violation> checkMainActivity(String kotlinWithComments) {
  final kotlin = stripCStyleComments(kotlinWithComments);
  final ok = RegExp(
    r'override\s+fun\s+shouldRestoreAndSaveState\s*\(\s*\)\s*(?::\s*Boolean\s*)?=\s*false\b',
  ).hasMatch(kotlin);
  return ok
      ? const <Violation>[]
      : const <Violation>[
          Violation(
            'android-restoration',
            'MainActivity لا تعيد shouldRestoreAndSaveState() = false (م2، ف1)',
          ),
        ];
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
  if (stripXmlComments(infoPlist).contains('UIBackgroundModes')) {
    v.add(
      const Violation(
        'ios-project',
        'Info.plist يحتوي UIBackgroundModes (ADR-001 س7)',
      ),
    );
  }
  if (!RegExp(r'PrivacyInfo\.xcprivacy in Resources').hasMatch(pbxproj)) {
    v.add(
      const Violation(
        'ios-privacy',
        'PrivacyInfo.xcprivacy غير مضاف إلى Resources في Runner (ت9، ف10)',
      ),
    );
  }
  return v;
}

/// رموز استعادة الحالة في iOS (م2). أي منها في مصدر Runner يُرفض.
final RegExp iosRestorationPattern = RegExp(
  r'restorationIdentifier|restorationClass|shouldSaveSecureApplicationState|'
  r'shouldRestoreSecureApplicationState|shouldSaveApplicationState|'
  r'shouldRestoreApplicationState|stateRestorationActivity',
);

List<Violation> checkIosRestoration(Directory runnerDir) {
  final v = <Violation>[];
  if (!runnerDir.existsSync()) return v;
  for (final f in runnerDir.listSync(recursive: true).whereType<File>()) {
    final p = f.path;
    final isXml = p.endsWith('.storyboard') || p.endsWith('.xib');
    final isCode = p.endsWith('.swift') || p.endsWith('.m') || p.endsWith('.h');
    if (!isXml && !isCode) continue;
    final raw = f.readAsStringSync();
    final text = isXml ? stripXmlComments(raw) : stripCStyleComments(raw);
    final m = iosRestorationPattern.firstMatch(text);
    if (m != null) {
      v.add(
        Violation(
          'ios-restoration',
          '${p.substring(runnerDir.parent.parent.path.length + 1)} يستخدم ${m.group(0)} (م2، ف1)',
        ),
      );
    }
  }
  return v;
}

/// `PrivacyInfo.xcprivacy`: لا تتبع، ولا نطاقات تتبع، ولا أنواع بيانات مجمّعة (ت9).
/// المحتوى النهائي (أسباب الواجهات المطلوبة) ينتظر privacy-officer في FE-13.
List<Violation> checkPrivacyManifest(String? plistWithComments) {
  if (plistWithComments == null) {
    return const <Violation>[
      Violation(
        'ios-privacy',
        'ios/Runner/PrivacyInfo.xcprivacy غير موجود (ت9)',
      ),
    ];
  }
  final plist = stripXmlComments(plistWithComments);
  final v = <Violation>[];
  if (!RegExp(r'<key>NSPrivacyTracking</key>\s*<false\s*/>').hasMatch(plist)) {
    v.add(const Violation('ios-privacy', 'NSPrivacyTracking ليس false'));
  }
  for (final key in <String>[
    'NSPrivacyTrackingDomains',
    'NSPrivacyCollectedDataTypes',
  ]) {
    if (!RegExp('<key>$key</key>\\s*(<array\\s*/>|<array>\\s*</array>)')
        .hasMatch(plist)) {
      v.add(Violation('ios-privacy', '$key يجب أن يكون مصفوفة فارغة'));
    }
  }
  return v;
}

/// كل فحوص المصدر (لا تحتاج بناءً).
List<Violation> runSourcePlatformChecks(Directory appRoot) {
  String read(String rel) => File('${appRoot.path}/$rel').readAsStringSync();
  String? readOrNull(String rel) {
    final f = File('${appRoot.path}/$rel');
    return f.existsSync() ? f.readAsStringSync() : null;
  }

  return <Violation>[
    ...checkSourceManifest(read('android/app/src/main/AndroidManifest.xml')),
    ...checkDataExtractionRules(
      read('android/app/src/main/res/xml/data_extraction_rules.xml'),
    ),
    ...checkAndroidGradle(read('android/app/build.gradle.kts')),
    ...checkMainActivity(
      read(
        'android/app/src/main/kotlin/org/smartmoney/hassalati/MainActivity.kt',
      ),
    ),
    ...checkIosProject(
      read('ios/Runner.xcodeproj/project.pbxproj'),
      read('ios/Runner/Info.plist'),
    ),
    ...checkIosRestoration(Directory('${appRoot.path}/ios/Runner')),
    ...checkPrivacyManifest(readOrNull('ios/Runner/PrivacyInfo.xcprivacy')),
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
