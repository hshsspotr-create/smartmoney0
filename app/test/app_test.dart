import 'package:core/l10n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hassalati/app.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: HassalatiApp()));
    await tester.pumpAndSettle();
  }

  testWidgets('العربية افتراضياً والاتجاه RTL', (tester) async {
    await pumpApp(tester);
    final context = tester.element(find.text('حصّالتي'));
    expect(Localizations.localeOf(context), const Locale('ar'));
    expect(Directionality.of(context), TextDirection.rtl);
    expect(appSupportedLocales, contains(const Locale('ar')));
  });

  testWidgets('عنوان الشاشة معرّف لقارئ الشاشة كعنوان', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester);
    expect(
      tester.getSemantics(find.text('حصّالتي')),
      matchesSemantics(label: 'حصّالتي', isHeader: true),
    );
    handle.dispose();
  });

  testWidgets('يحترم حجم الخط الذي يختاره النظام', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(tester);
    final context = tester.element(find.text('حصّالتي'));
    expect(MediaQuery.textScalerOf(context).scale(10), 20);
    expect(tester.takeException(), isNull);
  });
}
