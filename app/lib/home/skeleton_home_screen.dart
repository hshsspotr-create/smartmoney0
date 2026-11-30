import 'package:core/l10n.dart';
import 'package:material_ui/material_ui.dart';

/// شاشة مؤقتة للهيكل (FE-01) فقط. تُستبدل بـ `S-01`/`S-02` في مهام لاحقة.
///
/// تعرض اسم التطبيق وحده، فلا نص جديد يحتاج اعتماد kids-content-manager.
class SkeletonHomeScreen extends StatelessWidget {
  const SkeletonHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Semantics(
            header: true,
            child: Text(
              l10n.appTitle,
              style: Theme.of(context).textTheme.headlineLarge,
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
