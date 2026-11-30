import 'package:core/l10n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'router.dart';

/// جذر التطبيق.
///
/// - العربية افتراضياً، فيصبح الاتجاه RTL من مفوّض الترجمة.
/// - **لا `restorationScopeId`** هنا ولا في أي مكان آخر (ADR-000 البند 1، ف1).
///   الفحص `tool/checks` يُفشل CI إن ظهر.
class HassalatiApp extends ConsumerWidget {
  const HassalatiApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      debugShowCheckedModeBanner: false,
      locale: defaultAppLocale,
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      routerConfig: router,
    );
  }
}
