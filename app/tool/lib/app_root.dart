import 'dart:io';

/// مجلد `app/`: الوسيط الأول إن وُجد، وإلا يُستنتج من موقع السكربت
/// (`app/tool/bin/*.dart`).
Directory resolveAppRoot(List<String> args) {
  if (args.isNotEmpty) return Directory(args.first).absolute;
  return Directory.fromUri(Platform.script.resolve('../../')).absolute;
}
