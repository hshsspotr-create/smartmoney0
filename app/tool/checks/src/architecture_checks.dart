// فحوص معمارية آلية لـ FE-01 (ADR-000 البند 1 والبند 6):
//  1. حدود استيراد وحدة الضيف (متعدية: عبر أي سلسلة استيراد).
//  2. منع استعادة الحالة (`restorationScopeId` وأخواتها).
//  3. منع حزم قائمة المنع في pubspec.lock وفي أي استيراد.
//  4. تطابق إصدار Flutter مع `.flutter-version`.
//
// قائمة المنع الكاملة والمرجعية يملكها tech-lead في TL-03
// (`docs/security/dependencies.md`). القائمة هنا تطابق ADR-000 البند 6.

import 'dart:convert';
import 'dart:io';

import 'dart_sources.dart';

/// مخالفة واحدة برسالة مقروءة.
class Violation {
  const Violation(this.rule, this.message);

  final String rule;
  final String message;

  @override
  String toString() => '[$rule] $message';
}

// ---------------------------------------------------------------------------
// 1. حدود وحدة الضيف
// ---------------------------------------------------------------------------

/// مجلدات core الممنوعة على الضيف (نسبة إلى `packages/core/lib`).
const List<String> guestForbiddenCoreDirs = <String>['storage', 'sync', 'api'];

/// حزم ومكتبات الشبكة أو التخزين الممنوعة على الضيف.
///
/// `dart:io` ممنوعة لأنها تعطي `HttpClient` و`File` معاً (ف1، ب2).
/// `connectivity_plus` وأمثالها ممنوعة لأنه لا فحص اتصال في الضيف (ADR-001 إ3).
const Set<String> guestForbiddenExternal = <String>{
  'dart:io',
  'dart:html',
  'dart:ffi',
  'http',
  'http2',
  'dio',
  'web_socket_channel',
  'socket_io_client',
  'cronet_http',
  'cupertino_http',
  'graphql',
  'grpc',
  'chopper',
  'retrofit',
  'connectivity_plus',
  'internet_connection_checker',
  'internet_connection_checker_plus',
  'shared_preferences',
  'flutter_secure_storage',
  'path_provider',
  'sqflite',
  'drift',
  'hive',
  'isar',
};

List<Violation> checkGuestImportBoundaries(Directory appRoot) {
  final roots = localPackageRoots(appRoot);
  final guestDir = Directory('${appRoot.path}/lib/guest');
  final coreLib = canonicalPath(File('${appRoot.path}/packages/core/lib/x'));
  final coreLibDir = coreLib.substring(0, coreLib.length - 2);
  final forbiddenPrefixes = <String>[
    for (final d in guestForbiddenCoreDirs) '$coreLibDir/$d/',
    for (final d in guestForbiddenCoreDirs) '$coreLibDir/$d.dart',
  ];

  final violations = <Violation>[];
  final start = dartFilesUnder(guestDir);
  // BFS مع حفظ أول سلسلة وصلت إلى كل ملف، لعرضها في رسالة الخطأ.
  final chain = <String, List<String>>{};
  final queue = <File>[];
  for (final f in start) {
    final key = canonicalPath(f);
    chain[key] = <String>[_rel(appRoot, key)];
    queue.add(f);
  }
  while (queue.isNotEmpty) {
    final file = queue.removeAt(0);
    final key = canonicalPath(file);
    if (!file.existsSync()) continue;
    for (final d in parseDirectives(file.readAsStringSync())) {
      final r = resolveUri(d.uri, file, roots);
      final path = <String>[...chain[key]!, d.uri];
      if (r.external != null) {
        if (guestForbiddenExternal.contains(r.external)) {
          violations.add(
            Violation(
              'guest-boundary',
              'وحدة الضيف تصل إلى ${r.external}: ${path.join(' ← ')}',
            ),
          );
        }
        continue;
      }
      final target = canonicalPath(r.file!);
      if (forbiddenPrefixes.any(target.startsWith)) {
        violations.add(
          Violation(
            'guest-boundary',
            'وحدة الضيف تصل إلى ${_rel(appRoot, target)}: ${path.join(' ← ')}',
          ),
        );
        continue;
      }
      if (!chain.containsKey(target)) {
        chain[target] = path;
        queue.add(r.file!);
      }
    }
  }
  return violations;
}

// ---------------------------------------------------------------------------
// 2. منع استعادة الحالة
// ---------------------------------------------------------------------------

final RegExp _restorationPattern = RegExp(
  r'\b(restorationScopeId|restorationId|RestorationMixin|RootRestorationScope|'
  r'RestorationScope|RestorableProperty|Restorable[A-Z]\w*|restorablePush\w*)\b',
);

/// يفحص كود الإنتاج في كل الحزم المحلية (التعليقات مستثناة).
List<Violation> checkNoStateRestoration(Directory appRoot) {
  final violations = <Violation>[];
  for (final root in localPackageRoots(appRoot).values) {
    for (final file in dartFilesUnder(root)) {
      final code = stripDartComments(file.readAsStringSync());
      final lines = code.split('\n');
      for (var i = 0; i < lines.length; i++) {
        final m = _restorationPattern.firstMatch(lines[i]);
        if (m != null) {
          violations.add(
            Violation(
              'no-state-restoration',
              '${_rel(appRoot, canonicalPath(file))}:${i + 1} يستخدم '
                  '${m.group(1)} (ممنوع، ADR-000 البند 1، ف1)',
            ),
          );
        }
      }
    }
  }
  return violations;
}

// ---------------------------------------------------------------------------
// 3. قائمة المنع (ADR-000 البند 6)
// ---------------------------------------------------------------------------

/// أنماط أسماء حزم pub الممنوعة. القائمة غير حصرية، والمرجع TL-03.
final List<RegExp> bannedPubPackages = <RegExp>[
  RegExp(r'^firebase'), // firebase_core وكل عائلة Firebase
  RegExp(r'^cloud_firestore$'),
  RegExp(r'^cloud_functions$'),
  RegExp(r'^google_fonts$'),
  RegExp(r'^google_mobile_ads$'),
  RegExp(r'^google_analytics'),
  RegExp(r'^sentry'),
  RegExp(r'^bugsnag'),
  RegExp(r'^instabug'),
  RegExp(r'^datadog'),
  RegExp(r'^amplitude'),
  RegExp(r'^mixpanel'),
  RegExp(r'^segment_analytics'),
  RegExp(r'^flutter_segment$'),
  RegExp(r'^appsflyer'),
  RegExp(r'^adjust_sdk$'),
  RegExp(r'^flutter_branch_sdk$'),
  RegExp(r'^facebook_'),
  RegExp(r'^flutter_facebook'),
  RegExp(r'^onesignal'),
  RegExp(r'^advertising_id$'),
  RegExp(r'^app_tracking_transparency$'),
  RegExp(r'^unity_ads'),
  RegExp(r'^applovin'),
];

bool isBannedPackage(String name) =>
    bannedPubPackages.any((p) => p.hasMatch(name));

final RegExp _lockPackage = RegExp(r'^  ([a-z0-9_]+):\s*$', multiLine: true);

List<Violation> checkBannedPackages(Directory appRoot) {
  final violations = <Violation>[];
  final lockFiles = <File>[
    File('${appRoot.path}/pubspec.lock'),
    File('${appRoot.path}/packages/core/pubspec.lock'),
  ];
  for (final lock in lockFiles.where((f) => f.existsSync())) {
    final text = lock.readAsStringSync();
    final start = text.indexOf('packages:');
    final end = text.indexOf('\nsdks:');
    final section = text.substring(
      start < 0 ? 0 : start,
      end < 0 ? text.length : end,
    );
    for (final m in _lockPackage.allMatches(section)) {
      final name = m.group(1)!;
      if (isBannedPackage(name)) {
        violations.add(
          Violation(
            'banned-package',
            '${_rel(appRoot, canonicalPath(lock))} يحتوي الحزمة الممنوعة $name '
                '(ADR-000 البند 6)',
          ),
        );
      }
    }
  }
  final roots = localPackageRoots(appRoot);
  final scanDirs = <Directory>[
    ...roots.values,
    Directory('${appRoot.path}/test'),
    Directory('${appRoot.path}/packages/core/test'),
  ];
  for (final dir in scanDirs) {
    for (final file in dartFilesUnder(dir)) {
      for (final d in parseDirectives(file.readAsStringSync())) {
        if (!d.uri.startsWith('package:')) continue;
        final name = d.uri.substring(8).split('/').first;
        if (isBannedPackage(name)) {
          violations.add(
            Violation(
              'banned-package',
              '${_rel(appRoot, canonicalPath(file))} يستورد ${d.uri} '
                  '(ADR-000 البند 6)',
            ),
          );
        }
      }
    }
  }
  return violations;
}

// ---------------------------------------------------------------------------
// 4. تثبيت إصدار Flutter
// ---------------------------------------------------------------------------

String pinnedFlutterVersion(Directory appRoot) =>
    File('${appRoot.path}/.flutter-version').readAsStringSync().trim();

/// يقرأ إصدار Flutter الجاري من `FLUTTER_ROOT` (يضبطه `flutter test`
/// و`flutter pub run`)، أو من [flutterRoot] إن مُرّر.
String? runningFlutterVersion({String? flutterRoot}) {
  final root = flutterRoot ?? Platform.environment['FLUTTER_ROOT'];
  if (root == null) return null;
  final json = File('$root/bin/cache/flutter.version.json');
  if (json.existsSync()) {
    final data = jsonDecode(json.readAsStringSync());
    if (data is Map<String, Object?>) {
      final v = data['frameworkVersion'] ?? data['flutterVersion'];
      if (v is String) return v;
    }
  }
  final legacy = File('$root/version');
  return legacy.existsSync() ? legacy.readAsStringSync().trim() : null;
}

List<Violation> checkFlutterVersion(Directory appRoot, {String? flutterRoot}) {
  final pinned = pinnedFlutterVersion(appRoot);
  final running = runningFlutterVersion(flutterRoot: flutterRoot);
  if (running == null) {
    return <Violation>[
      const Violation(
        'flutter-version',
        'تعذّر تحديد إصدار Flutter الجاري (FLUTTER_ROOT غير مضبوط)',
      ),
    ];
  }
  if (running != pinned) {
    return <Violation>[
      Violation(
        'flutter-version',
        'Flutter الجاري $running لا يطابق المثبّت $pinned في .flutter-version '
            '(لا ترقية دون طلب دمج مستقل، ADR-000 البند 1)',
      ),
    ];
  }
  return const <Violation>[];
}

// ---------------------------------------------------------------------------

List<Violation> runAllArchitectureChecks(Directory appRoot) => <Violation>[
  ...checkGuestImportBoundaries(appRoot),
  ...checkNoStateRestoration(appRoot),
  ...checkBannedPackages(appRoot),
  ...checkFlutterVersion(appRoot),
];

String _rel(Directory appRoot, String absolute) {
  final base =
      '${canonicalPath(File('${appRoot.path}/x')).replaceFirst(RegExp(r'/x$'), '')}/';
  if (absolute.startsWith(base)) return absolute.substring(base.length);
  return absolute;
}
