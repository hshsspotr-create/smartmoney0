// فحوص معمارية آلية لـ FE-01 (ADR-000 البند 1 والبند 6):
//  1. حدود وحدة الضيف: متعدية، بقائمة سماح للمكتبات الخارجية، ومنع واجهات
//     الشبكة والقنوات والتخزين من Flutter SDK نفسه (م6).
//  2. سلامة الـ URI في كل الحزم المحلية: ثابت، ومخطط مسموح، وملف موجود، ولا روابط رمزية.
//  3. منع استعادة الحالة (`restorationScopeId` و`RestorationManager` وأخواتها).
//  4. منع حزم قائمة المنع في ملفات القفل وفي أي استيراد.
//  5. تطابق إصدار Flutter مع `.flutter-version`.
//
// هذه الفحوص طبقة حماية وقت البناء. **الضمان النهائي لوضع الضيف** هو اختبارات
// FE-06 وقت التشغيل (صفر كتابة على التخزين، وعميل HTTP يفشل عند أي استدعاء).
//
// قائمة المنع تُقرأ من `docs/security/package-denylist.txt` (المصدر الواحد، يملكه tech-lead).

import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/ast/token.dart';

import 'dart_sources.dart';
import 'guest_types.dart';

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

/// **قائمة سماح** لمكتبات `dart:` التي يصل إليها الضيف. `dart:io` و`dart:ffi`
/// و`dart:html` و`dart:isolate` وغيرها ممنوعة لأنها غير مدرجة.
const Set<String> guestAllowedDartLibraries = <String>{
  'dart:async',
  'dart:collection',
  'dart:convert',
  'dart:core',
  'dart:math',
  'dart:typed_data',
  // dart:ui غير مسموح (المراجعة الثانية FE-م6): منه `PlatformDispatcher.sendPlatformMessage`
  // يخاطب أي plugin أصلي. ما يحتاجه الضيف (Color وTextDirection...) يصله عبر package:flutter.
};

/// **قائمة سماح** للحزم الخارجية التي يصل إليها الضيف (مباشرة أو عبر ملفات محلية).
/// أي إضافة تمر بمراجعة tech-lead (TL-03)، وتُراجع أثرها على ف1 وب2.
const Set<String> guestAllowedPackages = <String>{
  'flutter',
  'flutter_localizations',
  'material_ui',
  'cupertino_ui',
  'flutter_riverpod',
  'riverpod',
  'go_router',
  'intl',
  'meta',
  'collection',
};

/// رموز من Flutter SDK (المسموح) تفتح طريقاً إلى الشبكة أو الكود الأصلي أو
/// التخزين أو خارج التطبيق. ممنوعة في كل ملف يصل إليه الضيف (م6).
const Set<String> guestForbiddenIdentifiers = <String>{
  // الشبكة
  'NetworkImage',
  'NetworkAssetBundle',
  'HttpOverrides',
  'HttpClient',
  'WebSocket',
  // القنوات إلى الكود الأصلي (تخاطب أي plugin تخزين أو شبكة مباشرة)
  'MethodChannel',
  'OptionalMethodChannel',
  'BasicMessageChannel',
  'EventChannel',
  'BinaryMessenger',
  'defaultBinaryMessenger',
  'SystemChannels',
  'PlatformViewLink',
  'AndroidView',
  'UiKitView',
  'AppKitView',
  'HtmlElementView',
  // رسائل المنصة الخام: الطبقة التي يُبنى عليها MethodChannel (المراجعة الثانية FE-م6)
  'PlatformDispatcher',
  'platformDispatcher',
  'SingletonFlutterWindow',
  'sendPlatformMessage',
  'sendPortPlatformMessage',
  'onPlatformMessage',
  'setMessageHandler',
  'setMockMessageHandler',
  'channelBuffers',
  'ChannelBuffers',
  'BackgroundIsolateBinaryMessenger',
  'PlatformMessageCallback',
  'PlatformMessageResponseCallback',
  // المراجعة الثالثة FE-م6: طرق أخرى إلى BinaryMessenger والواجهات الأصلية
  'createBinaryMessenger',
  'ServicesBinding',
  'PlatformViewsService',
  // خارج التطبيق
  'Clipboard',
};

/// صيغ `Class.member` الممنوعة على الضيف (مثل `Image.network`).
const Set<String> guestForbiddenMemberAccess = <String>{
  'Image.network',
  'FadeInImage.memoryNetwork',
  'FadeInImage.assetNetwork',
};

/// [closureOut] إن مُرّر، تُضاف إليه المسارات المطلقة لكل ملف محلي يصل إليه الضيف
/// (لفحص الأنواع المحلولة وتعليقات ignore).
List<Violation> checkGuestImportBoundaries(
  Directory appRoot, {
  Set<String>? closureOut,
}) {
  final roots = localPackageRoots(appRoot);
  final guestDir = Directory('${appRoot.path}/lib/guest');
  final coreLibDir = canonicalPath(File('${appRoot.path}/packages/core/lib/x'))
      .replaceFirst(RegExp(r'/x$'), '');
  final forbiddenPrefixes = <String>[
    for (final d in guestForbiddenCoreDirs) '$coreLibDir/$d/',
    for (final d in guestForbiddenCoreDirs) '$coreLibDir/$d.dart',
  ];

  final violations = <Violation>[];
  final tree = scanDartTree(guestDir);
  for (final link in tree.links) {
    violations.add(
      Violation(
        'guest-boundary',
        'رابط رمزي داخل وحدة الضيف: ${_rel(appRoot, link.path)} (ممنوع)',
      ),
    );
  }
  // BFS مع حفظ أول سلسلة وصلت إلى كل ملف، لعرضها في رسالة الخطأ.
  final chain = <String, List<String>>{};
  final queue = <File>[];
  for (final f in tree.files) {
    final key = canonicalPath(f);
    chain[key] = <String>[_rel(appRoot, key)];
    queue.add(f);
  }
  while (queue.isNotEmpty) {
    final file = queue.removeAt(0);
    final key = canonicalPath(file);
    final here = chain[key]!;
    if (FileSystemEntity.isLinkSync(file.path)) {
      violations.add(
        Violation(
          'guest-boundary',
          'رابط رمزي في سلسلة الضيف: ${here.join(' ← ')}',
        ),
      );
      continue;
    }
    if (!file.existsSync()) {
      violations.add(
        Violation(
          'guest-boundary',
          'ملف غير موجود في سلسلة الضيف: ${here.join(' ← ')}',
        ),
      );
      continue;
    }
    closureOut?.add(key);
    final source = file.readAsStringSync();
    final parsed = parseDart(source, path: key);
    for (final e in parsed.parseErrors) {
      violations.add(
        Violation('guest-boundary', 'تعذّر تحليل ${here.last}:$e'),
      );
    }
    violations.addAll(_forbiddenIdentifierUses(parsed, source, here));
    for (final d in parsed.directives) {
      final r = resolveUri(d.uri, file, roots);
      final path = <String>[...here, d.uri ?? '<غير ثابت>'];
      if (r.invalid != null) {
        violations.add(
          Violation('guest-boundary', '${r.invalid}: ${path.join(' ← ')}'),
        );
        continue;
      }
      if (r.external != null) {
        final ext = r.external!;
        final allowed = ext.startsWith('dart:')
            ? guestAllowedDartLibraries.contains(ext)
            : guestAllowedPackages.contains(ext);
        if (!allowed) {
          violations.add(
            Violation(
              'guest-boundary',
              'وحدة الضيف تصل إلى $ext وهي خارج قائمة السماح: ${path.join(' ← ')}',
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

List<Violation> _forbiddenIdentifierUses(
  ParsedDart parsed,
  String source,
  List<String> chain,
) {
  final v = <Violation>[];
  final tokens = parsed.tokens;
  for (var i = 0; i < tokens.length; i++) {
    final t = tokens[i];
    if (!t.isIdentifier) continue;
    String? hit;
    if (guestForbiddenIdentifiers.contains(t.lexeme)) {
      hit = t.lexeme;
    } else if (i + 2 < tokens.length &&
        tokens[i + 1].type == TokenType.PERIOD &&
        tokens[i + 2].isIdentifier) {
      final member = '${t.lexeme}.${tokens[i + 2].lexeme}';
      if (guestForbiddenMemberAccess.contains(member)) hit = member;
    }
    if (hit != null) {
      v.add(
        Violation(
          'guest-boundary',
          '${chain.last}:${parsed.lineOf(t, source)} يستخدم $hit (ممنوع على الضيف، م6)'
              '${chain.length > 1 ? ' عبر ${chain.join(' ← ')}' : ''}',
        ),
      );
    }
  }
  return v;
}

// ---------------------------------------------------------------------------
// 2. سلامة الـ URI والروابط الرمزية في كل الحزم المحلية
// ---------------------------------------------------------------------------

List<Violation> checkLocalUris(Directory appRoot) {
  final roots = localPackageRoots(appRoot);
  final v = <Violation>[];
  for (final root in roots.values) {
    final tree = scanDartTree(root);
    for (final link in tree.links) {
      v.add(Violation('uri', 'رابط رمزي ممنوع: ${_rel(appRoot, link.path)}'));
    }
    for (final file in tree.files) {
      final rel = _rel(appRoot, canonicalPath(file));
      for (final d in parseDirectives(file.readAsStringSync())) {
        final r = resolveUri(d.uri, file, roots);
        if (r.invalid != null) {
          v.add(Violation('uri', '$rel:${d.line} ${r.invalid}'));
        } else if (r.file != null && !r.file!.existsSync()) {
          v.add(
            Violation('uri', '$rel:${d.line} يشير إلى ملف غير موجود: ${d.uri}'),
          );
        }
      }
    }
  }
  return v;
}

// ---------------------------------------------------------------------------
// 3. منع استعادة الحالة
// ---------------------------------------------------------------------------

final RegExp restorationIdentifierPattern = RegExp(
  r'^(restorationScopeId|restorationId|restorationManager|rootBucket|'
  r'RestorationMixin|RootRestorationScope|RestorationScope|RestorationManager|'
  r'RestorationBucket|UnmanagedRestorationScope|RestorableProperty|'
  r'Restorable[A-Z]\w*|restorable[A-Z]\w*)$',
);

/// يفحص رموز الكود في كل الحزم المحلية (التعليقات ليست رموزاً، وما داخل
/// `${...}` يُفحص).
List<Violation> checkNoStateRestoration(Directory appRoot) {
  final violations = <Violation>[];
  for (final root in localPackageRoots(appRoot).values) {
    for (final file in dartFilesUnder(root)) {
      final source = file.readAsStringSync();
      final parsed = parseDart(source, path: file.path);
      for (final t in parsed.tokens) {
        if (t.isIdentifier && restorationIdentifierPattern.hasMatch(t.lexeme)) {
          violations.add(
            Violation(
              'no-state-restoration',
              '${_rel(appRoot, canonicalPath(file))}:${parsed.lineOf(t, source)} '
                  'يستخدم ${t.lexeme} (ممنوع، ADR-000 البند 1، ف1)',
            ),
          );
        }
      }
    }
  }
  return violations;
}

// ---------------------------------------------------------------------------
// 4. قائمة المنع (ADR-000 البند 6، وCLAUDE.md: لا مشتريات): من package-denylist.txt
// ---------------------------------------------------------------------------

/// قاعدة واحدة من `docs/security/package-denylist.txt` (المصدر الواحد، TL-03).
class DenyRule {
  DenyRule(this.ecosystem, this.source, this.line)
    : pattern = RegExp('^(?:$source)\$', caseSensitive: false);

  /// pub | maven | cocoapods | npm
  final String ecosystem;
  final String source;
  final int line;
  final RegExp pattern;
}

/// مسار قائمة المنع: `<جذر المستودع>/docs/security/package-denylist.txt`.
File denylistFile(Directory appRoot) =>
    File('${appRoot.absolute.parent.path}/docs/security/package-denylist.txt');

/// يقرأ القائمة. الصيغة: `<ecosystem> <regex>   # تعليق`، والمطابقة على الاسم
/// كاملاً دون حساسية لحالة الأحرف. أي سطر لا يطابق الصيغة يرمي [FormatException]
/// حتى لا تُتجاهل قاعدة بصمت.
List<DenyRule> parseDenylist(String text) {
  const ecosystems = <String>{'pub', 'maven', 'cocoapods', 'npm'};
  final rules = <DenyRule>[];
  final lines = text.split('\n');
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i];
    final hash = line.indexOf(RegExp(r'\s#|^#'));
    if (hash >= 0) line = line.substring(0, hash);
    line = line.trim();
    if (line.isEmpty) continue;
    final parts = line.split(RegExp(r'\s+'));
    if (parts.length != 2 || !ecosystems.contains(parts[0])) {
      throw FormatException(
        'package-denylist.txt:${i + 1} صيغة غير صحيحة: $line',
      );
    }
    rules.add(DenyRule(parts[0], parts[1], i + 1));
  }
  return rules;
}

/// أول قاعدة تطابق [name] في [ecosystem]، أو null.
DenyRule? matchDenylist(List<DenyRule> rules, String ecosystem, String name) {
  for (final r in rules) {
    if (r.ecosystem == ecosystem && r.pattern.hasMatch(name)) return r;
  }
  return null;
}

final RegExp _lockPackage = RegExp(r'^  ([a-z0-9_]+):\s*$', multiLine: true);

/// ملفات القفل التي تُفحص: التطبيق، وcore، وأداة الفحوص نفسها.
List<File> lockFiles(Directory appRoot) => <File>[
  File('${appRoot.path}/pubspec.lock'),
  File('${appRoot.path}/packages/core/pubspec.lock'),
  File('${appRoot.path}/tool/pubspec.lock'),
  File('${appRoot.parent.path}/parent-dashboard/pubspec.lock'),
];

/// ملفات قفل Gradle وCocoaPods إن وُجدت (تُنشأ عند أول بناء، انظر README).
File gradleLockfile(Directory appRoot) =>
    File('${appRoot.path}/android/app/gradle.lockfile');
File podfileLock(Directory appRoot) => File('${appRoot.path}/ios/Podfile.lock');

List<Violation> checkBannedPackages(
  Directory appRoot, {
  List<DenyRule>? rules,
}) {
  final List<DenyRule> deny;
  if (rules != null) {
    deny = rules;
  } else {
    final f = denylistFile(appRoot);
    if (!f.existsSync()) {
      return <Violation>[
        Violation(
          'banned-package',
          'قائمة المنع غير موجودة: ${f.path} (TL-03)',
        ),
      ];
    }
    try {
      deny = parseDenylist(f.readAsStringSync());
    } on FormatException catch (e) {
      return <Violation>[Violation('banned-package', e.message)];
    }
  }
  final violations = <Violation>[];
  void report(String where, String eco, String name) {
    final r = matchDenylist(deny, eco, name);
    if (r != null) {
      violations.add(
        Violation(
          'banned-package',
          '$where: $name ممنوع (package-denylist.txt:${r.line} «$eco ${r.source}»، ADR-000 البند 6)',
        ),
      );
    }
  }

  for (final lock in lockFiles(appRoot).where((f) => f.existsSync())) {
    final text = lock.readAsStringSync();
    final start = text.indexOf('packages:');
    final end = text.indexOf('\nsdks:');
    final section = text.substring(
      start < 0 ? 0 : start,
      end < 0 ? text.length : end,
    );
    for (final m in _lockPackage.allMatches(section)) {
      report(_rel(appRoot, canonicalPath(lock)), 'pub', m.group(1)!);
    }
  }
  // Gradle: سطور "group:artifact:version=configurations".
  final gradle = gradleLockfile(appRoot);
  if (gradle.existsSync()) {
    for (final line in gradle.readAsLinesSync()) {
      final m = RegExp(r'^([^#=:\s]+):([^:=\s]+):').firstMatch(line.trim());
      if (m != null) {
        report(
          'android/app/gradle.lockfile',
          'maven',
          '${m.group(1)}:${m.group(2)}',
        );
      }
    }
  }
  // CocoaPods: قسم PODS، سطور "  - Name (version)" و"    - Name/Sub (...)".
  final pods = podfileLock(appRoot);
  if (pods.existsSync()) {
    for (final m in RegExp(
      r'^\s+- "?([A-Za-z0-9_+./-]+)',
      multiLine: true,
    ).allMatches(pods.readAsStringSync())) {
      report('ios/Podfile.lock', 'cocoapods', m.group(1)!);
    }
  }
  final roots = localPackageRoots(appRoot);
  final scanDirs = <Directory>[
    ...roots.values,
    Directory('${appRoot.path}/test'),
    Directory('${appRoot.path}/packages/core/test'),
    Directory('${appRoot.path}/tool/lib'),
    Directory('${appRoot.path}/tool/bin'),
  ];
  for (final dir in scanDirs) {
    for (final file in dartFilesUnder(dir)) {
      for (final d in parseDirectives(file.readAsStringSync())) {
        final uri = d.uri;
        if (uri == null || !uri.startsWith('package:')) continue;
        report(
          '${_rel(appRoot, canonicalPath(file))}:${d.line}',
          'pub',
          uri.substring(8).split('/').first,
        );
      }
    }
  }
  return violations;
}

/// يقرأ `اسم ← إصدار` من ملف pubspec.lock.
Map<String, String> readLockVersions(String lock) {
  final out = <String, String>{};
  final entry = RegExp(
    r'^  ([a-z0-9_]+):\n(?:    .*\n)*?    version: "([^"]+)"',
    multiLine: true,
  );
  for (final m in entry.allMatches(lock)) {
    out[m.group(1)!] = m.group(2)!;
  }
  return out;
}

/// قفل `packages/core` ملتزم ويُفرض بـ `--enforce-lockfile` (المراجعة الثانية ت6).
/// كل حزمة فيه موجودة في قفل التطبيق يجب أن تكون بالإصدار نفسه، حتى يُحلَّل core
/// ويُختبر على الحل نفسه الذي يُبنى به التطبيق.
List<Violation> checkCoreLockMatchesApp(Directory appRoot) {
  final appLock = File('${appRoot.path}/pubspec.lock');
  final coreLock = File('${appRoot.path}/packages/core/pubspec.lock');
  if (!coreLock.existsSync()) {
    return const <Violation>[
      Violation(
        'core-lock',
        'packages/core/pubspec.lock غير موجود (يجب التزامه، ت6)',
      ),
    ];
  }
  if (!appLock.existsSync()) return const <Violation>[];
  final app = readLockVersions(appLock.readAsStringSync());
  final core = readLockVersions(coreLock.readAsStringSync());
  final v = <Violation>[];
  core.forEach((name, version) {
    final inApp = app[name];
    if (inApp != null && inApp != version) {
      v.add(
        Violation(
          'core-lock',
          'packages/core/pubspec.lock: $name $version، وفي app/pubspec.lock $inApp. '
              'وحّد الإصدار (flutter pub get في packages/core بعد app)',
        ),
      );
    }
  });
  return v;
}

// ---------------------------------------------------------------------------
// 5. تثبيت إصدار Flutter
// ---------------------------------------------------------------------------

String pinnedFlutterVersion(Directory appRoot) =>
    File('${appRoot.path}/.flutter-version').readAsStringSync().trim();

/// يقرأ إصدار Flutter الجاري من [flutterRoot] أو `FLUTTER_ROOT`، وإلا من
/// موقع `dart` الجاري (`<flutter>/bin/cache/dart-sdk/bin/dart`).
String? runningFlutterVersion({String? flutterRoot}) {
  var root = flutterRoot ?? Platform.environment['FLUTTER_ROOT'];
  if (root == null) {
    final exe = File(Platform.resolvedExecutable).absolute.path;
    final marker = exe.indexOf('/bin/cache/dart-sdk/');
    if (marker > 0) root = exe.substring(0, marker);
  }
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
        'تعذّر تحديد إصدار Flutter الجاري (اضبط FLUTTER_ROOT أو شغّل dart من Flutter)',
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
  ...checkLocalUris(appRoot),
  ...checkNoStateRestoration(appRoot),
  ...checkBannedPackages(appRoot),
  ...checkCoreLockMatchesApp(appRoot),
  ...checkFlutterVersion(appRoot),
];

/// كل الفحوص، ومعها فحص الأنواع المحلولة وتعليقات ignore في ملفات الضيف.
Future<List<Violation>> runAllArchitectureChecksWithTypes(
  Directory appRoot,
) async {
  final closure = <String>{};
  final boundary = checkGuestImportBoundaries(appRoot, closureOut: closure);
  String rel(String p) => _rel(appRoot, p);
  return <Violation>[
    ...boundary,
    ...checkGuestIgnoreComments(closure, rel),
    ...await checkGuestResolvedTypes(appRoot, closure, rel),
    ...checkLocalUris(appRoot),
    ...checkNoStateRestoration(appRoot),
    ...checkBannedPackages(appRoot),
    ...checkCoreLockMatchesApp(appRoot),
    ...checkFlutterVersion(appRoot),
  ];
}

String _rel(Directory appRoot, String absolute) {
  final base =
      '${canonicalPath(File('${appRoot.path}/x')).replaceFirst(RegExp(r'/x$'), '')}/';
  final a = absolute.startsWith('/') ? absolute : canonicalPath(File(absolute));
  if (a.startsWith(base)) return a.substring(base.length);
  return a;
}
