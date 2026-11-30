import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hassalati_tool/hassalati_checks.dart';

/// `flutter test` يُشغَّل من `app/tool/`.
final Directory appRoot = Directory.current.parent;

/// مشروع مصغّر مؤقت بالبنية نفسها (lib/guest وpackages/core/lib/...).
Directory _fixture(
  Map<String, String> files, {
  String flutterVersion = '3.50.1',
}) {
  final root = Directory.systemTemp.createTempSync('fe01_arch_');
  addTearDown(() => root.deleteSync(recursive: true));
  final app = Directory('${root.path}/app')..createSync();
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
    File('${app.path}/$rel')
      ..createSync(recursive: true)
      ..writeAsStringSync(content);
  });
  return app;
}

List<Violation> _guest(Directory root) => checkGuestImportBoundaries(root);

void main() {
  group('المشروع الحالي', () {
    test('لا مخالفات معمارية', () {
      expect(runAllArchitectureChecks(appRoot), isEmpty);
    });

    test('ولا مخالفات مع فحص الأنواع المحلولة', () async {
      expect(await runAllArchitectureChecksWithTypes(appRoot), isEmpty);
    }, timeout: const Timeout(Duration(minutes: 3)));
  });

  group('المراجعة الثالثة FE-م6: الأنواع المحلولة وتعليقات ignore', () {
    /// مشروع مصغّر قابل للتحليل بالأنواع: ينسخ package_config الخاص بالتطبيق
    /// (مسارات حزم pub مطلقة، والمحلية نسبية وتطابق بنية المشروع المصغّر).
    Directory typedFixture(Map<String, String> files) {
      final root = _fixture(files);
      final cfg = File('${appRoot.path}/.dart_tool/package_config.json');
      File('${root.path}/.dart_tool/package_config.json')
        ..createSync(recursive: true)
        ..writeAsStringSync(cfg.readAsStringSync());
      return root;
    }

    Future<List<Violation>> typed(Directory root) async {
      final closure = <String>{};
      checkGuestImportBoundaries(root, closureOut: closure);
      String rel(String p) => p.substring(root.path.length + 1);
      return <Violation>[
        ...checkGuestIgnoreComments(closure, rel),
        ...await checkGuestResolvedTypes(root, closure, rel),
      ];
    }

    const t = Timeout(Duration(minutes: 3));

    test('ملف المراجع n4.dart: createBinaryMessenger مع ignore', () async {
      final root = typedFixture({
        'lib/guest/n4.dart':
            "import 'package:flutter/services.dart';\n"
            '\n'
            'Future<void> saveGuestProgress() async {\n'
            '  // ignore: invalid_use_of_protected_member\n'
            '  final m = ServicesBinding.instance.createBinaryMessenger();\n'
            "  await m.send('plugins.flutter.io/shared_preferences', ByteData(8));\n"
            '}\n',
      });
      final names = _guest(root).map((v) => v.message).join('\n');
      expect(
        names,
        allOf(contains('createBinaryMessenger'), contains('ServicesBinding')),
      );
      final text = (await typed(root)).map((v) => v.message).join('\n');
      expect(text, contains('تعليق ignore'));
      expect(text, contains('BinaryMessenger'));
    }, timeout: t);

    test('ملف المراجع n5.dart: PlatformViewsService', () async {
      final root = typedFixture({
        'lib/guest/n5.dart':
            "import 'package:flutter/services.dart';\n"
            'Future<void> launch() async {\n'
            "  await PlatformViewsService.initAndroidView(id: 1, viewType: 'x', layoutDirection: TextDirection.ltr).create();\n"
            '}\n',
      });
      expect(
        _guest(root).map((v) => v.message).join(),
        contains('PlatformViewsService'),
      );
      final text = (await typed(root)).map((v) => v.message).join('\n');
      expect(text, contains('AndroidViewController'));
    }, timeout: t);

    test('النوع يُكشف دون أي اسم ممنوع (WidgetsBinding يرث ServicesBinding، وView.of)', () async {
      final root = typedFixture({
        'lib/guest/a.dart':
            "import 'package:flutter/widgets.dart';\n"
            'Object f(BuildContext c) => WidgetsBinding.instance;\n'
            'Object g(BuildContext c) => View.of(c);\n',
      });
      expect(_guest(root), isEmpty);
      final text = (await typed(root)).map((v) => v.message).join('\n');
      expect(text, contains('WidgetsBinding'));
      expect(text, contains('FlutterView'));
    }, timeout: t);

    test('عبر دالة مساعدة في ملف محلي خارج الضيف', () async {
      final root = typedFixture({
        'lib/guest/a.dart':
            "import '../util/m.dart';\n"
            "Future<void> f() async { await messenger().send('x', null); }\n",
        'lib/util/m.dart':
            "import 'package:flutter/services.dart';\n"
            'typedef Msg = BinaryMessenger;\n'
            'Msg messenger() => throw UnimplementedError();\n',
      });
      final text = (await typed(root)).map((v) => v.message).join('\n');
      expect(text, contains('lib/guest/a.dart'));
      expect(text, contains('lib/util/m.dart'));
    }, timeout: t);

    test('كود ضيف عادي لا مخالفات فيه', () async {
      final root = typedFixture({
        'lib/guest/a.dart':
            "import 'package:flutter/widgets.dart';\n"
            'class G extends StatelessWidget {\n'
            '  const G({super.key});\n'
            '  @override\n'
            "  Widget build(BuildContext context) => const Text('x', textDirection: TextDirection.rtl);\n"
            '}\n',
      });
      expect(await typed(root), isEmpty);
    }, timeout: t);

    test('ignore_for_file ممنوع أيضاً', () async {
      final root = typedFixture({
        'lib/guest/a.dart':
            '// ignore_for_file: deprecated_member_use\nvoid f() {}\n',
      });
      expect(await typed(root), hasLength(1));
    }, timeout: t);

    test('غياب package_config مخالفة لا تخطٍّ', () async {
      final root = _fixture({'lib/guest/a.dart': 'void f() {}\n'});
      final closure = <String>{};
      checkGuestImportBoundaries(root, closureOut: closure);
      expect(
        await checkGuestResolvedTypes(root, closure, (p) => p),
        hasLength(1),
      );
    });
  });

  group('حدود وحدة الضيف', () {
    test('يُسمح بـ core/settings وبحزم قائمة السماح', () {
      final root = _fixture({
        'lib/guest/a.dart':
            "import 'package:core/settings.dart';\n"
            "import 'package:flutter/widgets.dart';\n"
            "import 'package:flutter_riverpod/flutter_riverpod.dart';\n"
            "import 'dart:async';\n",
      });
      expect(_guest(root), isEmpty);
    });

    for (final dir in guestForbiddenCoreDirs) {
      test('يُمنع الاستيراد المباشر لـ core/$dir', () {
        final root = _fixture({
          'lib/guest/a.dart': "import 'package:core/$dir/$dir.dart';\n",
        });
        expect(_guest(root), hasLength(1));
      });
    }

    test('يُمنع الوصول عبر سلسلة استيراد (متعدٍّ)', () {
      final root = _fixture({
        'lib/guest/a.dart': "import '../lesson/engine.dart';\n",
        'lib/lesson/engine.dart':
            "export 'package:hassalati/lesson/sink.dart';\n",
        'lib/lesson/sink.dart': "import 'package:core/storage/storage.dart';\n",
      });
      final v = _guest(root);
      expect(v, hasLength(1));
      expect(v.single.message, contains('engine.dart'));
    });

    test('يُمنع الوصول عبر barrel في core يصدّر storage', () {
      final root = _fixture({
        'lib/guest/a.dart': "import 'package:core/core.dart';\n",
        'packages/core/lib/core.dart': "export 'storage/storage.dart';\n",
      });
      expect(_guest(root), hasLength(1));
    });

    test('مسار نسبي يخرج من lib/ إلى core/storage يُمنع', () {
      final root = _fixture({
        'lib/guest/a.dart':
            "import '../../packages/core/lib/storage/storage.dart';\n",
      });
      expect(_guest(root), hasLength(1));
    });

    test('قائمة سماح: حزم الشبكة وdart:io وأي حزمة غير مدرجة تُمنع', () {
      final root = _fixture({
        'lib/guest/a.dart': "import 'package:http/http.dart' as http;\n",
        'lib/guest/b.dart': "import 'dart:io';\n",
        'lib/guest/c.dart':
            "import 'stub.dart' if (dart.library.io) 'package:dio/dio.dart';\n",
        'lib/guest/stub.dart': 'library;\n',
        'lib/guest/d.dart': "import 'package:web_socket_channel/io.dart';\n",
        'lib/guest/e.dart': "import 'package:cached_network_image/cached_network_image.dart';\n",
        'lib/guest/f.dart': "import 'dart:isolate';\n",
      });
      expect(_guest(root), hasLength(6));
    });

    test('الاستيراد داخل تعليق لا يُحسب', () {
      final root = _fixture({
        'lib/guest/a.dart':
            "// import 'package:core/storage/storage.dart';\n"
            "/* import 'dart:io'; */\n",
      });
      expect(_guest(root), isEmpty);
    });

    test('ملفات خارج الضيف قد تستورد storage', () {
      final root = _fixture({
        'lib/account/a.dart': "import 'package:core/storage/storage.dart';\n",
      });
      expect(_guest(root), isEmpty);
    });

    group('انحدار م1 (أشكال التجاوز من مراجعة FE-01)', () {
      test('1. نص فيه استيفاء يحتوي /* قبل الاستيراد', () {
        final root = _fixture({
          'lib/guest/b3.dart':
              "@Deprecated('\${'/*'}')\n"
              "import 'package:core/api/api.dart'; // */\n",
        });
        final v = _guest(root);
        expect(v, hasLength(1));
        expect(v.single.message, contains('core/lib/api/api.dart'));
      });

      test('2. نصوص متجاورة في الـ URI', () {
        final root = _fixture({
          'lib/guest/b4.dart':
              "import 'package:core/'\n    'storage/storage.dart';\n",
        });
        final v = _guest(root);
        expect(v, hasLength(1));
        expect(v.single.message, contains('core/lib/storage/storage.dart'));
      });

      test('3. مخطط file: يُرفض (وأي مخطط غير package: وdart:)', () {
        final root = _fixture({});
        final target = '${root.path}/packages/core/lib/storage/storage.dart';
        File('${root.path}/lib/guest/b5.dart')
          ..createSync(recursive: true)
          ..writeAsStringSync("import 'file://$target';\n");
        File('${root.path}/lib/guest/b6.dart')
          ..createSync(recursive: true)
          ..writeAsStringSync("import '$target';\n");
        expect(_guest(root), hasLength(2));
        expect(checkLocalUris(root), hasLength(2));
      });

      test('توجيه بلا مسافة أو بعد تعليق توضيحي يُكشف أيضاً', () {
        final root = _fixture({
          'lib/guest/b1.dart': "import'package:core/storage/storage.dart';\n",
          'lib/guest/b2.dart':
              "@Deprecated('x')import 'package:core/sync/sync.dart';\n",
        });
        expect(_guest(root), hasLength(2));
      });

      test('ملف محلي غير موجود في السلسلة مخالفة لا تخطٍّ', () {
        final root = _fixture({'lib/guest/a.dart': "import 'missing.dart';\n"});
        expect(_guest(root), hasLength(1));
      });
    });

    test('رابط رمزي داخل الضيف يُرفض (ت3)', () {
      final root = _fixture({});
      Directory('${root.path}/lib/guest').createSync(recursive: true);
      Link('${root.path}/lib/guest/x.dart')
          .createSync('${root.path}/packages/core/lib/storage/storage.dart');
      expect(_guest(root), isNotEmpty);
      expect(checkLocalUris(root), isNotEmpty);
    });

    group('واجهات SDK الممنوعة على الضيف (م6)', () {
      const cases = <String, String>{
        'NetworkImage': "final i = NetworkImage('x');",
        'Image.network': "final w = Image.network('x');",
        'MethodChannel': "const c = MethodChannel('x');",
        'BasicMessageChannel': 'BasicMessageChannel<Object?>? c;',
        'EventChannel': "const c = EventChannel('x');",
        'HttpOverrides': 'HttpOverrides? o;',
        'NetworkAssetBundle': 'NetworkAssetBundle? b;',
        'SystemChannels': 'final c = SystemChannels.platform;',
        'Clipboard': 'void f() { Clipboard.setData(ClipboardData(text: "")); }',
      };
      cases.forEach((name, code) {
        test(name, () {
          final root = _fixture({
            'lib/guest/a.dart':
                "import 'package:flutter/widgets.dart';\n$code\n",
          });
          final v = _guest(root);
          expect(v, hasLength(1), reason: v.join('\n'));
          expect(v.single.message, contains(name));
        });
      });

      group('المراجعة الثانية FE-م6: رسائل المنصة الخام', () {
        test('ملف المراجع n1.dart (dart:ui وsendPlatformMessage)', () {
          final root = _fixture({
            'lib/guest/n1.dart':
                "import 'dart:typed_data';\n"
                "import 'dart:ui';\n"
                '\n'
                'void saveGuestProgress() {\n'
                '  PlatformDispatcher.instance.sendPlatformMessage(\n'
                "    'plugins.flutter.io/shared_preferences',\n"
                '    ByteData(8),\n'
                '    (ByteData? reply) {},\n'
                '  );\n'
                '}\n',
          });
          final text = _guest(root).map((v) => v.message).join('\n');
          expect(text, contains('dart:ui'));
          expect(text, contains('PlatformDispatcher'));
          expect(text, contains('sendPlatformMessage'));
        });

        const cases = <String, String>{
          'channelBuffers': "Future<void> f(ByteData d) => ServicesBinding.instance.channelBuffers.push('x', d, (_) {});",
          'platformDispatcher': "Future<void> f() async { await WidgetsBinding.instance.platformDispatcher.sendPlatformMessage('x', null, null); }",
          'setMessageHandler':
              'void f(BinaryMessengerLike m) { m.setMessageHandler(null); }',
          'ChannelBuffers': 'ChannelBuffers? b;',
          'BackgroundIsolateBinaryMessenger':
              'final m = BackgroundIsolateBinaryMessenger.instance;',
          'onPlatformMessage':
              'void f(Object w) { (w as dynamic).onPlatformMessage; }',
        };
        cases.forEach((name, code) {
          test(name, () {
            final root = _fixture({
              'lib/guest/a.dart':
                  "import 'package:flutter/services.dart';\n$code\n",
            });
            final text = _guest(root).map((v) => v.message).join('\n');
            expect(text, contains(name));
          });
        });

        test('ui.window.sendPlatformMessage عبر بادئة', () {
          final root = _fixture({
            'lib/guest/a.dart':
                "import 'package:flutter/widgets.dart' as ui;\n"
                "void f() { ui.window.sendPlatformMessage('x', null, null); }\n",
          });
          expect(_guest(root), hasLength(1));
        });

        test('rootBundle للأصول المضمّنة مسموح', () {
          final root = _fixture({
            'lib/guest/a.dart':
                "import 'package:flutter/services.dart';\n"
                "Future<void> f() => rootBundle.load('x');\n",
          });
          expect(_guest(root), isEmpty);
        });
      });

      test('عبر ملف محلي خارج الضيف أيضاً', () {
        final root = _fixture({
          'lib/guest/a.dart': "import '../widgets/pic.dart';\n",
          'lib/widgets/pic.dart': "final i = NetworkImage('x');\n",
        });
        expect(_guest(root), hasLength(1));
      });

      test('الاسم في تعليق أو نص لا يُحسب', () {
        final root = _fixture({
          'lib/guest/a.dart': "// NetworkImage\nconst s = 'MethodChannel';\n",
        });
        expect(_guest(root), isEmpty);
      });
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

    test('م2: restorationManager وrootBucket وRestorationBucket', () {
      final root = _fixture({
        'lib/r1.dart':
            'void f() {\n'
            '  ServicesBinding.instance.restorationManager.rootBucket.then(\n'
            "    (RestorationBucket? b) => b?.write<String>('k', 'v'),\n"
            '  );\n'
            '}\n',
      });
      expect(checkNoStateRestoration(root), hasLength(3));
    });

    test('م1: الاستيفاء الذي يحتوي /* لا يُخفي restorationScopeId', () {
      final root = _fixture({
        'lib/r2.dart':
            "const String _s = '\${'/*'}';\n"
            'final Widget w = MaterialApp(restorationScopeId: _s); // */\n',
      });
      expect(checkNoStateRestoration(root), hasLength(1));
    });

    test('ذكره في تعليق لا يُعدّ استخداماً', () {
      final root = _fixture({
        'lib/app.dart': '/// لا restorationScopeId هنا.\nvoid f() {}\n',
      });
      expect(checkNoStateRestoration(root), isEmpty);
    });
  });

  group('قائمة المنع (docs/security/package-denylist.txt)', () {
    final rules = parseDenylist(denylistFile(appRoot).readAsStringSync());

    test('القائمة الحقيقية تُقرأ وفيها قواعد للبيئات الأربع', () {
      expect(
        rules.map((r) => r.ecosystem).toSet(),
        containsAll(<String>['pub', 'maven', 'cocoapods', 'npm']),
      );
    });

    test('أسماء ممنوعة (م7) وأسماء مسموحة', () {
      for (final name in <String>[
        'firebase_core',
        'firebase_crashlytics',
        'google_fonts',
        'google_mobile_ads',
        'sentry_flutter',
        'advertising_id',
        'in_app_purchase',
        'in_app_purchase_android',
        'purchases_flutter',
        'android_id',
        'platform_device_id',
        'posthog_flutter',
        'amplify_analytics_pinpoint',
        'Firebase_Core',
      ]) {
        expect(matchDenylist(rules, 'pub', name), isNotNull, reason: name);
      }
      for (final name in <String>[
        'meta',
        'flutter_riverpod',
        'go_router',
        'intl',
        'analyzer',
        'payment_x_not_pay',
      ]) {
        expect(matchDenylist(rules, 'pub', name), isNull, reason: name);
      }
    });

    test('المطابقة على الاسم كاملاً ودون حساسية لحالة الأحرف', () {
      final r = parseDenylist('pub pay\nmaven com\\.stripe:.*\n');
      expect(matchDenylist(r, 'pub', 'pay'), isNotNull);
      expect(matchDenylist(r, 'pub', 'PAY'), isNotNull);
      expect(matchDenylist(r, 'pub', 'paycheck'), isNull);
      expect(matchDenylist(r, 'pub', 'xpay'), isNull);
      expect(matchDenylist(r, 'maven', 'com.stripe:stripe-android'), isNotNull);
      expect(matchDenylist(r, 'pub', 'com.stripe:stripe-android'), isNull);
    });

    test('سطر بصيغة خاطئة يُرفض لا يُتجاهل', () {
      expect(() => parseDenylist('pub\n'), throwsFormatException);
      expect(() => parseDenylist('gem rails\n'), throwsFormatException);
    });

    test(
      'يُكتشف في pubspec.lock وgradle.lockfile وPodfile.lock والاستيراد',
      () {
        final root = _fixture({
          'pubspec.lock':
              'packages:\n'
              '  firebase_core:\n'
              '    dependency: "direct main"\n'
              '  go_router:\n'
              '    dependency: "direct main"\n'
              'sdks:\n'
              '  dart: ">=3.14.0"\n',
          'android/app/gradle.lockfile':
              '# comment\n'
              'com.google.android.gms:play-services-ads-identifier:18.0.1=releaseRuntimeClasspath\n'
              'androidx.core:core:1.13.1=releaseRuntimeClasspath\n'
              'empty=\n',
          'ios/Podfile.lock':
              'PODS:\n'
              '  - Flutter (1.0.0)\n'
              '  - FirebaseAnalytics (10.0.0):\n'
              '    - GoogleAppMeasurement (= 10.0.0)\n'
              'DEPENDENCIES:\n',
          'lib/theme.dart':
              "import 'package:google_fonts/google_fonts.dart';\n",
        });
        final v = checkBannedPackages(root, rules: rules);
        final text = v.map((e) => e.message).join('\n');
        expect(
          text,
          allOf(
            contains('firebase_core'),
            contains('play-services-ads-identifier'),
            contains('FirebaseAnalytics'),
            contains('GoogleAppMeasurement'),
            contains('google_fonts'),
          ),
        );
        expect(v, hasLength(5));
      },
    );

    test('غياب ملف القائمة مخالفة', () {
      final root = _fixture({});
      expect(checkBannedPackages(root), hasLength(1));
    });
  });

  group('قفل core يطابق قفل التطبيق (ت6)', () {
    String lock(String v) =>
        'packages:\n'
        '  meta:\n'
        '    dependency: transitive\n'
        '    description:\n'
        '      name: meta\n'
        '    source: hosted\n'
        '    version: "$v"\n'
        'sdks:\n';

    test('مطابق', () {
      final root = _fixture({
        'pubspec.lock': lock('1.19.0'),
        'packages/core/pubspec.lock': lock('1.19.0'),
      });
      expect(checkCoreLockMatchesApp(root), isEmpty);
    });

    test('إصدار مختلف أو قفل مفقود يُرفض', () {
      final root = _fixture({
        'pubspec.lock': lock('1.19.0'),
        'packages/core/pubspec.lock': lock('1.20.0'),
      });
      expect(checkCoreLockMatchesApp(root), hasLength(1));
      final missing = _fixture({'pubspec.lock': lock('1.19.0')});
      expect(checkCoreLockMatchesApp(missing), hasLength(1));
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
    test(
      'يتجاهل part of ويقرأ show/hide والاستيراد الشرطي والنصوص المتجاورة',
      () {
        final d = parseDirectives(
          'library x;\n'
          "import 'a.dart' show A;\n"
          "export 'b.dart' hide B;\n"
          "import 'e.dart'\n    if (dart.library.io) 'f.dart'\n    if (dart.library.js_interop) 'g.dart';\n"
          "import 'h' '.dart';\n"
          "part 'c.dart';\n"
          "final s = 'import \"z.dart\"';\n",
        ).map((e) => e.uri).toList();
        expect(d, <String?>[
          'a.dart',
          'b.dart',
          'e.dart',
          'f.dart',
          'g.dart',
          'h.dart',
          'c.dart',
        ]);
      },
    );

    test('URI فيه استيفاء قيمته null (يُرفض لاحقاً)', () {
      final d = parseDirectives(r"import '${x}.dart';");
      expect(d.single.uri, isNull);
    });
  });
}
