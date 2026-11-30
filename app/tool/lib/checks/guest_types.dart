// فحص حدود الضيف **بالأنواع المحلولة** (المراجعة الثالثة FE-م6).
//
// قائمة الرموز الممنوعة بالأسماء تُتجاوز متى وُجد طريق آخر إلى الكائن نفسه مع
// استدلال النوع، مثل `ServicesBinding.instance.createBinaryMessenger().send(...)`.
// هذا الفحص يحلّ كل ملف يصل إليه الضيف بـ `AnalysisContextCollection`، ويرفض أي
// تعبير نوعه الثابت (أو أحد أنواعه الأعلى) من الأنواع الممنوعة، أياً كان اسم الوصول.
//
// يحتاج `.dart_tool/package_config.json` في مجلد التطبيق (`flutter pub get`).
// غيابه، أو أي import غير محلول في ملفات الضيف، مخالفة لا تخطٍّ.

import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/diagnostic/diagnostic.dart' show Severity;

import 'architecture_checks.dart' show Violation;

/// أنواع ممنوعة على الضيف، ومعها كل ما يرث منها أو ينفذها.
/// المفتاح اسم النوع، والقيمة سبب مختصر.
const Map<String, String> guestForbiddenTypes = <String, String>{
  'BinaryMessenger': 'قناة رسائل إلى الكود الأصلي',
  'PlatformDispatcher': 'رسائل المنصة الخام',
  'FlutterView': 'واجهة المنصة الخام (platformDispatcher)',
  'ChannelBuffers': 'مخازن قنوات المنصة',
  'MethodChannel': 'قناة إلى plugin أصلي',
  'BasicMessageChannel': 'قناة إلى plugin أصلي',
  'EventChannel': 'قناة إلى plugin أصلي',
  'ServicesBinding': 'يعطي createBinaryMessenger وchannelBuffers',
  'PlatformViewController': 'واجهة أصلية مضمّنة',
  'PlatformViewsService': 'واجهات أصلية مضمّنة',
  'NetworkImage': 'تحميل من الشبكة',
  'NetworkAssetBundle': 'تحميل من الشبكة',
  'HttpClient': 'شبكة',
  'HttpOverrides': 'شبكة',
  'WebSocket': 'شبكة',
};

/// مكتبات يُرفض أي نوع منها في كود الضيف.
const Set<String> guestForbiddenTypeLibraries = <String>{
  'dart:io',
  'dart:ffi',
  'dart:isolate',
  'dart:html',
};

/// ملفات مولّدة تُستثنى من منع تعليقات `ignore` (لا من فحص الأنواع).
bool _isGenerated(String path) =>
    path.replaceAll(r'\', '/').contains('/packages/core/lib/l10n/generated/');

final RegExp _ignoreComment = RegExp(r'//\s*ignore(_for_file)?\s*:');

/// يمنع `// ignore:` و`// ignore_for_file:` في كل ملف يصل إليه الضيف، حتى لا يُسكت
/// تحذير مثل `invalid_use_of_protected_member` (المراجعة الثالثة FE-م6).
List<Violation> checkGuestIgnoreComments(
  Iterable<String> closure,
  String Function(String) rel,
) {
  final v = <Violation>[];
  for (final path in closure) {
    if (_isGenerated(path)) continue;
    final file = File(path);
    if (!file.existsSync()) continue;
    final lines = file.readAsLinesSync();
    for (var i = 0; i < lines.length; i++) {
      if (_ignoreComment.hasMatch(lines[i])) {
        v.add(
          Violation(
            'guest-boundary',
            '${rel(path)}:${i + 1} تعليق ignore ممنوع في ملفات الضيف (يُسكت تحذيرات المحلل)',
          ),
        );
      }
    }
  }
  return v;
}

/// يفحص [closure] (مسارات مطلقة لملفات Dart محلية يصل إليها الضيف) بالأنواع المحلولة.
Future<List<Violation>> checkGuestResolvedTypes(
  Directory appRoot,
  Iterable<String> closure,
  String Function(String) rel,
) async {
  final files = closure.where((p) => File(p).existsSync()).toList()..sort();
  if (files.isEmpty) return const <Violation>[];
  final config = File('${appRoot.path}/.dart_tool/package_config.json');
  if (!config.existsSync()) {
    return <Violation>[
      Violation(
        'guest-types',
        'لا يوجد ${config.path}: شغّل flutter pub get قبل الفحص (فحص الأنواع إلزامي)',
      ),
    ];
  }
  // المسارات يجب أن تكون مطلقة وموحّدة (دون / في الآخر ودون .. ).
  final collection = AnalysisContextCollection(
    includedPaths: files,
    sdkPath: dartSdkPath(),
  );
  final v = <Violation>[];
  try {
    for (final path in files) {
      final ctx = collection.contextFor(path);
      final result = await ctx.currentSession.getResolvedUnit(path);
      if (result is! ResolvedUnitResult) {
        v.add(Violation('guest-types', 'تعذّر تحليل ${rel(path)} بالأنواع'));
        continue;
      }
      for (final d in result.diagnostics) {
        if (d.severity == Severity.error) {
          final line = result.lineInfo.getLocation(d.offset).lineNumber;
          v.add(
            Violation(
              'guest-types',
              '${rel(path)}:$line خطأ تحليل (يمنع التحقق بالأنواع): ${d.message}',
            ),
          );
        }
      }
      final visitor = _ForbiddenTypeVisitor();
      result.unit.accept(visitor);
      for (final hit in visitor.hits) {
        final line = result.lineInfo.getLocation(hit.offset).lineNumber;
        v.add(
          Violation(
            'guest-types',
            '${rel(path)}:$line تعبير من النوع ${hit.type} (${hit.reason})، ممنوع على الضيف',
          ),
        );
      }
    }
  } finally {
    await collection.dispose();
  }
  return v;
}

/// مسار Dart SDK الذي يحلّل به analyzer. تحت `flutter test` يكون الملف التنفيذي
/// flutter_tester لا dart، فيُؤخذ من FLUTTER_ROOT.
String? dartSdkPath() {
  final exe = File(Platform.resolvedExecutable).absolute.path
      .replaceAll(r'\', '/');
  const marker = '/bin/cache/dart-sdk/';
  final i = exe.indexOf(marker);
  if (i > 0) return exe.substring(0, i + marker.length - 1);
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root != null && Directory('$root/bin/cache/dart-sdk').existsSync()) {
    return '$root/bin/cache/dart-sdk';
  }
  return null;
}

class _Hit {
  _Hit(this.offset, this.type, this.reason);

  final int offset;
  final String type;
  final String reason;
}

String? _forbiddenReason(DartType? type) {
  if (type is! InterfaceType) return null;
  for (final t in <InterfaceType>[type, ...type.allSupertypes]) {
    final element = t.element;
    final name = element.name;
    final reason = guestForbiddenTypes[name];
    if (reason != null) return reason;
    final lib = element.library.uri.toString();
    if (guestForbiddenTypeLibraries.contains(lib)) return 'نوع من $lib';
  }
  return null;
}

class _ForbiddenTypeVisitor extends RecursiveAstVisitor<void> {
  final List<_Hit> hits = <_Hit>[];

  void _check(Expression node) {
    final type = node.staticType;
    final reason = _forbiddenReason(type);
    if (reason != null) {
      hits.add(_Hit(node.offset, type!.getDisplayString(), reason));
    }
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    _check(node);
    super.visitMethodInvocation(node);
  }

  @override
  void visitPropertyAccess(PropertyAccess node) {
    _check(node);
    super.visitPropertyAccess(node);
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    _check(node);
    super.visitPrefixedIdentifier(node);
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    // المعرّفات داخل PrefixedIdentifier/PropertyAccess تُفحص مع الأب، فنتجنب التكرار.
    final parent = node.parent;
    if (parent is! PrefixedIdentifier &&
        !(parent is PropertyAccess && parent.propertyName == node) &&
        !(parent is MethodInvocation && parent.methodName == node)) {
      _check(node);
    }
    super.visitSimpleIdentifier(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    _check(node);
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitFunctionExpressionInvocation(FunctionExpressionInvocation node) {
    _check(node);
    super.visitFunctionExpressionInvocation(node);
  }

  @override
  void visitIndexExpression(IndexExpression node) {
    _check(node);
    super.visitIndexExpression(node);
  }

  @override
  void visitAsExpression(AsExpression node) {
    _check(node);
    super.visitAsExpression(node);
  }

  @override
  void visitAwaitExpression(AwaitExpression node) {
    _check(node);
    super.visitAwaitExpression(node);
  }

  @override
  void visitNamedType(NamedType node) {
    // تصريح بنوع ممنوع (متغير أو معامل أو نوع إرجاع) حتى دون تعبير.
    final reason = _forbiddenReason(node.type);
    if (reason != null) {
      hits.add(_Hit(node.offset, node.type!.getDisplayString(), reason));
    }
    super.visitNamedType(node);
  }
}
