// قراءة ملفات Dart في المشروع بمحلل Dart الرسمي (`package:analyzer`):
// توجيهات import/export/part ورموز الكود، دون تعابير نمطية.
//
// السبب (مراجعة FE-01، م1): التحليل النصي كان يُخدع بنص فيه استيفاء يحتوي `/*`،
// وبنصوص متجاورة في الـ URI، وبمخطط `file:`. المحلل يطابق قواعد اللغة نفسها.

import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';

/// جذور الحزم المحلية: اسم الحزمة ← مجلد `lib/` الخاص بها.
///
/// `parent_area` تُضاف إن وُجد `../parent-dashboard/lib` (PD-01).
Map<String, Directory> localPackageRoots(Directory appRoot) {
  final roots = <String, Directory>{
    'hassalati': Directory('${appRoot.path}/lib'),
    'core': Directory('${appRoot.path}/packages/core/lib'),
  };
  final parentArea = Directory('${appRoot.parent.path}/parent-dashboard/lib');
  if (parentArea.existsSync()) {
    roots['parent_area'] = parentArea;
  }
  return roots;
}

/// محتوى مجلد: ملفات `.dart`، والروابط الرمزية (تُرفض لأنها تتجاوز الحدود، ت3).
class DartTree {
  DartTree(this.files, this.links);

  final List<File> files;
  final List<Link> links;
}

DartTree scanDartTree(Directory dir) {
  final files = <File>[];
  final links = <Link>[];
  if (!dir.existsSync()) return DartTree(files, links);
  for (final entity in dir.listSync(recursive: true, followLinks: false)) {
    final p = entity.path.replaceAll(r'\', '/');
    if (p.contains('/.dart_tool/') || p.contains('/build/')) continue;
    if (entity is Link) {
      links.add(entity);
    } else if (entity is File && p.endsWith('.dart')) {
      files.add(entity);
    }
  }
  files.sort((a, b) => a.path.compareTo(b.path));
  return DartTree(files, links);
}

List<File> dartFilesUnder(Directory dir) => scanDartTree(dir).files;

/// توجيه استيراد أو تصدير أو part.
class Directive {
  const Directive(this.kind, this.uri, {this.line = 0});

  final String kind; // import | export | part

  /// قيمة الـ URI الثابتة بعد ضم النصوص المتجاورة، أو null إن لم تكن ثابتة
  /// (فيها استيفاء). القيمة null مخالفة دائماً.
  final String? uri;
  final int line;

  @override
  String toString() => "$kind '${uri ?? '<غير ثابت>'}'";
}

/// ملف Dart محلَّل: التوجيهات، ورموز الكود (دون التعليقات)، وأخطاء التحليل.
class ParsedDart {
  ParsedDart(this.directives, this.tokens, this.parseErrors);

  final List<Directive> directives;

  /// كل رموز الكود بالترتيب. التعليقات ليست رموزاً، أما ما داخل `${...}`
  /// في النصوص فرموز عادية.
  final List<Token> tokens;
  final List<String> parseErrors;

  int lineOf(Token t, String source) =>
      '\n'.allMatches(source.substring(0, t.offset)).length + 1;
}

ParsedDart parseDart(String source, {String path = 'input.dart'}) {
  final result = parseString(
    content: source,
    path: path,
    throwIfDiagnostics: false,
  );
  final unit = result.unit;
  final lineInfo = result.lineInfo;
  final directives = <Directive>[];
  void add(String kind, StringLiteral uri) {
    directives.add(
      Directive(
        kind,
        uri.stringValue,
        line: lineInfo.getLocation(uri.offset).lineNumber,
      ),
    );
  }

  for (final d in unit.directives) {
    switch (d) {
      case ImportDirective():
        add('import', d.uri);
        for (final c in d.configurations) {
          add('import', c.uri);
        }
      case ExportDirective():
        add('export', d.uri);
        for (final c in d.configurations) {
          add('export', c.uri);
        }
      case PartDirective():
        add('part', d.uri);
      case PartOfDirective():
      case LibraryDirective():
        break;
    }
  }

  final tokens = <Token>[];
  var t = unit.beginToken;
  while (!t.isEof) {
    tokens.add(t);
    final next = t.next;
    if (next == null || identical(next, t)) break;
    t = next;
  }
  final errors = <String>[
    for (final e in result.errors)
      '${lineInfo.getLocation(e.offset).lineNumber}: ${e.message}',
  ];
  return ParsedDart(directives, tokens, errors);
}

/// يستخرج التوجيهات فقط (للاختبارات والاستخدام البسيط).
List<Directive> parseDirectives(String source) => parseDart(source).directives;

/// نتيجة حلّ مسار.
class ResolvedUri {
  const ResolvedUri.local(this.file) : external = null, invalid = null;
  const ResolvedUri.external(this.external) : file = null, invalid = null;
  const ResolvedUri.invalid(this.invalid) : file = null, external = null;

  final File? file;

  /// `dart:io`، أو اسم الحزمة الخارجية مثل `http`.
  final String? external;

  /// سبب الرفض: URI غير ثابت، أو مخطط غير مسموح (`file:` و`http:`...).
  final String? invalid;
}

final RegExp _scheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:');

ResolvedUri resolveUri(
  String? uri,
  File from,
  Map<String, Directory> packageRoots,
) {
  if (uri == null) {
    return const ResolvedUri.invalid('URI غير ثابت (فيه استيفاء)');
  }
  if (uri.startsWith('dart:')) return ResolvedUri.external(uri);
  if (uri.startsWith('package:')) {
    final rest = uri.substring('package:'.length);
    final slash = rest.indexOf('/');
    final name = slash < 0 ? rest : rest.substring(0, slash);
    final path = slash < 0 ? '' : rest.substring(slash + 1);
    final root = packageRoots[name];
    if (root == null) return ResolvedUri.external(name);
    return ResolvedUri.local(File(_normalize('${root.path}/$path')));
  }
  if (_scheme.hasMatch(uri) || uri.startsWith('/') || uri.startsWith(r'\')) {
    return ResolvedUri.invalid(
      'مخطط أو مسار مطلق غير مسموح في "$uri" (المسموح package: وdart: والمسار النسبي)',
    );
  }
  return ResolvedUri.local(File(_normalize('${from.parent.path}/$uri')));
}

String _normalize(String path) {
  final isAbsolute = path.startsWith('/');
  final parts = <String>[];
  for (final part in path.replaceAll(r'\', '/').split('/')) {
    if (part.isEmpty || part == '.') continue;
    if (part == '..' && parts.isNotEmpty && parts.last != '..') {
      parts.removeLast();
    } else {
      parts.add(part);
    }
  }
  return '${isAbsolute ? '/' : ''}${parts.join('/')}';
}

/// مسار مطلق موحّد لمقارنة الملفات.
String canonicalPath(File file) => _normalize(file.absolute.path);

/// يزيل تعليقات `//` و`/* */` من نصوص Kotlin وGradle (لا Dart: Dart يمر بالمحلل).
/// يحترم النصوص بين علامات تنصيص مزدوجة، ومنها `"""`.
String stripCStyleComments(String source) {
  final out = StringBuffer();
  var i = 0;
  while (i < source.length) {
    if (source.startsWith('"""', i)) {
      final end = source.indexOf('"""', i + 3);
      final stop = end < 0 ? source.length : end + 3;
      out.write(source.substring(i, stop));
      i = stop;
      continue;
    }
    final c = source[i];
    if (c == '"') {
      var j = i + 1;
      while (j < source.length && source[j] != '"' && source[j] != '\n') {
        if (source[j] == r'\') j++;
        j++;
      }
      final stop = j < source.length ? j + 1 : source.length;
      out.write(source.substring(i, stop));
      i = stop;
      continue;
    }
    if (source.startsWith('//', i)) {
      while (i < source.length && source[i] != '\n') {
        i++;
      }
      continue;
    }
    if (source.startsWith('/*', i)) {
      var depth = 1;
      i += 2;
      while (i < source.length && depth > 0) {
        if (source.startsWith('/*', i)) {
          depth++;
          i += 2;
        } else if (source.startsWith('*/', i)) {
          depth--;
          i += 2;
        } else {
          if (source[i] == '\n') out.write('\n');
          i++;
        }
      }
      continue;
    }
    out.write(c);
    i++;
  }
  return out.toString();
}

/// يزيل تعليقات XML (`<!-- ... -->`) قبل التحليل (ت1).
String stripXmlComments(String xml) =>
    xml.replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');
