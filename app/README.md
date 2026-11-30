# app/ — تطبيق الطفل «حصّالتي» (Flutter)

المالك: frontend-dev. المراجع: `docs/architecture/adr-000-stack.md` و`adr-001-lesson-001-technical-decisions.md` والمهمة FE-01.

> كل رصيد في التطبيق **رصيد محاكاة** تعليمي (`simulatedBalance`)، ولا أموال حقيقية.

## الإصدار المثبّت
- Flutter **3.50.1** (stable، Dart 3.14.0) في `.flutter-version`. لا ترقية دون طلب دمج مستقل. الفحص المعماري يرفض أي إصدار آخر.
- Android: `minSdk = 26` صراحة في `android/app/build.gradle.kts` (Flutter 3.50.1 يدعم 24 فما فوق).
- iOS: `IPHONEOS_DEPLOYMENT_TARGET = 15.0` في كل الإعدادات، وهو أيضاً الحد الأدنى في قالب Flutter 3.50.1.

## البنية
| المسار | المحتوى |
|---|---|
| `lib/` | غلاف التطبيق (`app.dart`، و`router.dart` بـ go_router، وRiverpod) |
| `lib/guest/` | وضع الضيف (FE-06). ممنوع عليه `core/storage` و`core/sync` و`core/api` وحزم الشبكة و`dart:io` |
| `packages/core/` | الترجمة (gen-l10n، والعربية افتراضياً)، والإعدادات (`AgeGroup`)، ومجلدات فارغة لـ `storage` و`sync` و`api` |
| `../parent-dashboard/` | حزمة `parent_area`، وتُضاف حزمة مسار في `pubspec.yaml` عند PD-01 (السطر معلّق) |
| `tool/checks/` | الفحوص الآلية (Dart فقط، دون تبعيات) |
| `tool/size/` | سكربتات قياس الحجم |

## الأوامر
```bash
tool/ci.sh                  # pub get، وتطابق الترجمة المولّدة، والتنسيق، والفحوص المعمارية، وanalyze، وtest
tool/ci.sh --android        # ومعه بناء AAB للإصدار وفحص الـ manifest المدمج (يحتاج Android SDK)
tool/build_android_release.sh   # AAB مع R8 و--obfuscate و--split-debug-info خارج المستودع
tool/size/measure_android_size.sh [--no-sample-assets]   # bundletool get-size total لـ arm64-v8a (يحتاج BUNDLETOOL_JAR)
tool/size/measure_ios_size.sh [--no-sample-assets]       # App Thinning Size Report (macOS وXcode وHASSALATI_IOS_TEAM_ID)
```
- رموز التصحيح تُكتب في `$HASSALATI_SYMBOLS_DIR` (الافتراضي `~/.hassalati/symbols`). السكربت يرفض أي مسار داخل المستودع.
- توقيع الإصدار من ملف خارج المستودع يُشير إليه `HASSALATI_SIGNING_PROPERTIES` (TL-02). دونه يُوقَّع بمفتاح debug لقياس الحجم فقط.
- أصول القياس العيّنة تُنشأ في نسخة مؤقتة خارج المستودع (`tool/size/make_probe_copy.sh`)، ولا تدخل المستودع.

## الفحوص الآلية (`dart run tool/checks/check_architecture.dart`)
1. حدود الضيف، متعدية عبر أي سلسلة import/export/part، ومنها الاستيراد الشرطي.
2. لا `restorationScopeId` ولا `restorationId` ولا `RestorationMixin` ولا `Restorable*` في كود الحزم.
3. قائمة المنع (ADR-000 البند 6) في `pubspec.lock` وفي أي استيراد. المرجع الكامل TL-03.
4. تطابق إصدار Flutter.
5. إعداد المنصتين في المصدر: الأذونات، وإزالة AD_ID، و`allowBackup`/`fullBackupContent`/`dataExtractionRules`، و`enableOnBackInvokedCallback`، وminSdk، وR8، وهدف iOS، وغياب `UIBackgroundModes`.

`tool/checks/check_android_manifest.dart` يفحص الـ manifest **المدمج** بعد البناء.

## الكردية (`ckb`) لاحقاً
أضف `packages/core/lib/l10n/arb/app_ckb.arb` ثم `flutter gen-l10n` في `packages/core`، ومفوّضاً مخصصاً لترجمات Material/Cupertino (ADR-001 س12).
