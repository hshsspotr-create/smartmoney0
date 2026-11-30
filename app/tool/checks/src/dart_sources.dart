// أدوات مشتركة لقراءة ملفات Dart في المشروع: إزالة التعليقات واستخراج
// توجيهات import/export/part وحلّ مساراتها.
//
// لا تعتمد على أي حزمة خارجية (dart:io فقط)، حتى لا تحتاج مراجعة تبعيات.

import 'dart:io';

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

/// كل ملفات `.dart` تحت [dir] (دون المولّدة في `.dart_tool` و`build`).
List<File> dartFilesUnder(Directory dir) {
  if (!dir.existsSync()) return <File>[];
  final files = <File>[];
  for (final entity in dir.listSync(recursive: true, followLinks: false)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final p = entity.path.replaceAll(r'\', '/');
    if (p.contains('/.dart_tool/') || p.contains('/build/')) continue;
    files.add(entity);
  }
  files.sort((a, b) => a.path.compareTo(b.path));
  return files;
}

/// يزيل التعليقات (`//` و`/* */`) مع الإبقاء على النصوص بين علامات التنصيص.
String stripDartComments(String source) {
  final out = StringBuffer();
  var i = 0;
  String? quote; // علامة التنصيص المفتوحة حالياً، أو null.
  var triple = false;
  var raw = false;
  while (i < source.length) {
    final c = source[i];
    final next = i + 1 < source.length ? source[i + 1] : '';
    if (quote != null) {
      if (!raw && c == r'\') {
        out.write(c);
        if (next.isNotEmpty) out.write(next);
        i += 2;
        continue;
      }
      if (triple && source.startsWith(quote * 3, i)) {
        out.write(quote * 3);
        i += 3;
        quote = null;
        continue;
      }
      if (!triple && (c == quote || c == '\n')) {
        out.write(c);
        i += 1;
        quote = null;
        continue;
      }
      out.write(c);
      i += 1;
      continue;
    }
    if (c == '/' && next == '/') {
      while (i < source.length && source[i] != '\n') {
        i += 1;
      }
      continue;
    }
    if (c == '/' && next == '*') {
      var depth = 1;
      i += 2;
      while (i < source.length && depth > 0) {
        if (source.startsWith('/*', i)) {
          depth += 1;
          i += 2;
        } else if (source.startsWith('*/', i)) {
          depth -= 1;
          i += 2;
        } else {
          if (source[i] == '\n') out.write('\n');
          i += 1;
        }
      }
      continue;
    }
    if (c == "'" || c == '"') {
      raw = i > 0 && source[i - 1] == 'r';
      triple = source.startsWith(c * 3, i);
      quote = c;
      out.write(triple ? c * 3 : c);
      i += triple ? 3 : 1;
      continue;
    }
    out.write(c);
    i += 1;
  }
  return out.toString();
}

/// توجيه استيراد أو تصدير أو part في ملف.
class Directive {
  const Directive(this.kind, this.uri);

  final String kind; // import | export | part
  final String uri;

  @override
  String toString() => "$kind '$uri'";
}

final RegExp _directiveStart = RegExp(
  r'''(?:^|[;\s])(import|export|part)\s+(?!of\b)(['"])([^'"]+)\2''',
  multiLine: true,
);
final RegExp _conditionalUri = RegExp(
  r'''\bif\s*\([^)]*\)\s*(['"])([^'"]+)\1''',
);

/// يستخرج كل التوجيهات، ومنها مسارات الاستيراد الشرطي
/// (`import 'a.dart' if (dart.library.io) 'b.dart';`).
List<Directive> parseDirectives(String source) {
  final code = stripDartComments(source);
  final result = <Directive>[];
  for (final match in _directiveStart.allMatches(code)) {
    final kind = match.group(1)!;
    result.add(Directive(kind, match.group(3)!));
    final end = code.indexOf(';', match.end);
    if (end < 0) continue;
    final tail = code.substring(match.end, end);
    for (final cond in _conditionalUri.allMatches(tail)) {
      result.add(Directive(kind, cond.group(2)!));
    }
  }
  return result;
}

/// نتيجة حلّ مسار: ملف محلي، أو مكتبة خارجية (`dart:io` أو `package:http`).
class ResolvedUri {
  const ResolvedUri.local(this.file) : external = null;
  const ResolvedUri.external(this.external) : file = null;

  final File? file;

  /// `dart:io`، أو اسم الحزمة الخارجية مثل `http`.
  final String? external;
}

ResolvedUri resolveUri(
  String uri,
  File from,
  Map<String, Directory> packageRoots,
) {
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
