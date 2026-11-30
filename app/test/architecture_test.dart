import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/checks/src/architecture_checks.dart';
import '../tool/checks/src/dart_sources.dart';

/// مشروع مصغّر مؤقت بالبنية نفسها (lib/guest وpackages/core/lib/...).
Directory _fixture(
  Map<String, String> files, {
  String flutterVersion = '3.50.1',
}) {
  final root = Directory.systemTemp.createTempSync('fe01_arch_');
  addTearDown(() => root.deleteSync(recursive: true));
  final all = <String, String>{
    'pubspec.yaml': 'name: hassalati\n',
    '.flutter-version': '$flutterVersion\n',
    'packages/core/lib/storage/storage.dart': 'library;\n',
    'packages/core/lib/sync/sync.dart': 'library;\n',
    'packages/core/lib/api/api.dart': 'library;\n',
    'packages/core/lib/settings.dart': 'library;\n',
    ...files,
  };
  all.forEach((rel, content) {
    File('${root.path}/$rel')
      ..createSync(recursive: true)
      ..writeAsStringSync(content);
  });
  return root;
}

void main() {
  final appRoot = Directory.current;

  group('المشروع الحالي', () {
    test('لا مخالفات معمارية', () {
      expect(runAllArchitectureChecks(appRoot), isEmpty);
    });
  });

  group('حدود وحدة الضيف', () {
    test('يُسمح بـ core/settings', () {
      final root = _fixture({
        'lib/guest/a.dart': "import 'package:core/settings.dart';\n",
      });
      expect(checkGuestImportBoundaries(root), isEmpty);
    });

    for (final dir in guestForbiddenCoreDirs) {
      test('يُمنع الاستيراد المباشر لـ core/$dir', () {
        final root = _fixture({
          'lib/guest/a.dart': "import 'package:core/$dir/$dir.dart';\n",
        });
        expect(checkGuestImportBoundaries(root), hasLength(1));
      });
    }

    test('يُمنع الوصول عبر سلسلة استيراد (متعدٍّ)', () {
      final root = _fixture({
        'lib/guest/a.dart': "import '../lesson/engine.dart';\n",
        'lib/lesson/engine.dart':
            "export 'package:hassalati/lesson/sink.dart';\n",
        'lib/lesson/sink.dart': "import 'package:core/storage/storage.dart';\n",
      });
      final v = checkGuestImportBoundaries(root);
      expect(v, hasLength(1));
      expect(v.single.message, contains('engine.dart'));
    });

    test('يُمنع الوصول عبر barrel في core يصدّر storage', () {
      final root = _fixture({
        'lib/guest/a.dart': "import 'package:core/core.dart';\n",
        'packages/core/lib/core.dart': "export 'storage/storage.dart';\n",
      });
      expect(checkGuestImportBoundaries(root), hasLength(1));
    });

    test('تُمنع حزم الشبكة وdart:io، ومنها الاستيراد الشرطي', () {
      final root = _fixture({
        'lib/guest/a.dart': "import 'package:http/http.dart' as http;\n",
        'lib/guest/b.dart': "import 'dart:io';\n",
        'lib/guest/c.dart':
            "import 'stub.dart' if (dart.library.io) 'package:dio/dio.dart';\n",
        'lib/guest/stub.dart': 'library;\n',
        'lib/guest/d.dart': "import 'package:web_socket_channel/io.dart';\n",
      });
      expect(checkGuestImportBoundaries(root), hasLength(4));
    });

    test('الاستيراد داخل تعليق لا يُحسب', () {
      final root = _fixture({
        'lib/guest/a.dart':
            "// import 'package:core/storage/storage.dart';\n"
            "/* import 'dart:io'; */\n",
      });
      expect(checkGuestImportBoundaries(root), isEmpty);
    });

    test('ملفات خارج الضيف قد تستورد storage', () {
      final root = _fixture({
        'lib/account/a.dart': "import 'package:core/storage/storage.dart';\n",
      });
      expect(checkGuestImportBoundaries(root), isEmpty);
    });
  });

  group('منع استعادة الحالة', () {
    test('يُكتشف restorationScopeId في الكود', () {
      final root = _fixture({
        'lib/app.dart': "final x = MaterialApp(restorationScopeId: 'app');\n",
      });
      expect(checkNoStateRestoration(root), hasLength(1));
    });

    test('يُكتشف في core وأشكال أخرى', () {
      final root = _fixture({
        'packages/core/lib/w.dart':
            'class S extends State<W> with RestorationMixin {}\n'
            'final r = RestorableInt(0);\n',
        'lib/router.dart': "GoRouter(restorationScopeId: 'r');\n",
      });
      expect(checkNoStateRestoration(root), hasLength(3));
    });

    test('ذكره في تعليق أو نص لا يُعدّ استخداماً في التعليق', () {
      final root = _fixture({
        'lib/app.dart': '/// لا restorationScopeId هنا.\nvoid f() {}\n',
      });
      expect(checkNoStateRestoration(root), isEmpty);
    });
  });

  group('قائمة المنع (ADR-000 البند 6)', () {
    test('أسماء ممنوعة', () {
      for (final name in <String>[
        'firebase_core',
        'firebase_analytics',
        'firebase_crashlytics',
        'google_fonts',
        'google_mobile_ads',
        'sentry_flutter',
        'advertising_id',
        'onesignal_flutter',
      ]) {
        expect(isBannedPackage(name), isTrue, reason: name);
      }
      for (final name in <String>[
        'meta',
        'flutter_riverpod',
        'go_router',
        'intl',
      ]) {
        expect(isBannedPackage(name), isFalse, reason: name);
      }
    });

    test('يُكتشف في pubspec.lock وفي الاستيراد', () {
      final root = _fixture({
        'pubspec.lock':
            'packages:\n'
            '  firebase_core:\n'
            '    dependency: "direct main"\n'
            '  go_router:\n'
            '    dependency: "direct main"\n'
            'sdks:\n'
            '  dart: ">=3.14.0"\n',
        'lib/theme.dart': "import 'package:google_fonts/google_fonts.dart';\n",
      });
      final v = checkBannedPackages(root);
      expect(
        v.map((e) => e.message).join('\n'),
        allOf(contains('firebase_core'), contains('google_fonts')),
      );
      expect(v, hasLength(2));
    });
  });

  group('تثبيت إصدار Flutter', () {
    test('الإصدار الجاري يطابق .flutter-version', () {
      expect(checkFlutterVersion(appRoot), isEmpty);
      expect(pinnedFlutterVersion(appRoot), '3.50.1');
    });

    test('عدم التطابق يُرفض', () {
      final root = _fixture({}, flutterVersion: '0.0.1');
      expect(checkFlutterVersion(root), hasLength(1));
    });
  });

  group('parseDirectives', () {
    test('يتجاهل part of ويقرأ show/hide والاستيراد الشرطي', () {
      final d = parseDirectives(
        'library x;\n'
        "import 'a.dart' show A;\n"
        "export 'b.dart' hide B;\n"
        "part 'c.dart';\n"
        "part of 'd.dart';\n"
        "import 'e.dart'\n    if (dart.library.io) 'f.dart'\n    if (dart.library.js_interop) 'g.dart';\n"
        "final s = 'import \"z.dart\"';\n",
      ).map((e) => e.uri).toList();
      expect(d, <String>[
        'a.dart',
        'b.dart',
        'c.dart',
        'e.dart',
        'f.dart',
        'g.dart',
      ]);
    });
  });
}
