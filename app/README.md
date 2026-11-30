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
| `tool/` | حزمة أدوات مستقلة `hassalati_tool` (`pubspec.yaml` و`pubspec.lock` ملتزمان): الفحوص الآلية بـ `package:analyzer` (معتمد بشروط في TL-03)، وسكربتات البناء. لا تدخل التطبيق |
| `tool/size/` | سكربتات قياس الحجم |

## الأوامر
```bash
flutter --disable-analytics && dart --disable-analytics   # مرة واحدة لكل مطوّر (telemetry الأداة)
tool/ci.sh                  # pub get بالقفل، وتطابق الترجمة، والتنسيق، والفحوص المعمارية، وanalyze وtest (app وcore وtool)
tool/ci.sh --android        # ومعه بناء AAB للتحقق (توقيع debug) وفحص الـ manifest المدمج. يشغّله .github/workflows/app.yml
tool/build_android_release.sh   # AAB للإصدار: يتطلب HASSALATI_SIGNING_PROPERTIES، مع R8 و--obfuscate و--split-debug-info خارج المستودع
tool/size/measure_android_size.sh [--no-sample-assets]   # bundletool get-size total لـ arm64-v8a (يحتاج BUNDLETOOL_JAR)
tool/size/measure_ios_size.sh [--no-sample-assets]       # App Thinning Size Report (macOS وXcode وHASSALATI_IOS_TEAM_ID)
(cd tool && dart run bin/check_architecture.dart)        # الفحوص وحدها
```
- **التوقيع (م3):** بناء release دون `HASSALATI_SIGNING_PROPERTIES` (ملف خارج المستودع، TL-02) **يُرفض** في Gradle وفي السكربت. حارس Gradle مربوط بمهام تغليف release وتوقيعها في الرسم البياني (`assembleRelease` و`bundleRelease` و`packageRelease*` و`signRelease*` و`installRelease` و`validateSigningRelease`)، فيلتقط `assemble` و`build` و`bundle` أيضاً. أما مهام الاختبار واللنت (`lintRelease` و`compileReleaseKotlin`) فلا تُرفض لأنها لا تنتج حزمة موقّعة. الاستثناء الوحيد `HASSALATI_ALLOW_DEBUG_SIGNING=1`، ويضبطه `ci.sh --android` وسكربت قياس Android فقط، ومخرجه لا يُوزّع.
- رموز التصحيح ونسخة `mapping.txt` من R8 تُكتب في `$HASSALATI_SYMBOLS_DIR` (الافتراضي `~/.hassalati/symbols`). السكربت يرفض أي مسار داخل المستودع قبل إنشائه.
- أصول القياس العيّنة تُنشأ في نسخة مؤقتة خارج المستودع (`tool/size/make_probe_copy.sh`)، دون ملفات التوقيع أو `local.properties`.

## الفحوص الآلية (`tool/bin/check_architecture.dart`)
تحليل نحوي حقيقي بـ `package:analyzer` (لا تعابير نمطية على Dart):
1. **حدود الضيف**، متعدية. ويُحلَّل كل ملف يصل إليه الضيف **بالأنواع** (`AnalysisContextCollection`): أي تعبير أو تصريح نوعه `BinaryMessenger` أو `PlatformDispatcher` أو `FlutterView` أو `ServicesBinding` (ومنه `WidgetsBinding.instance`) أو قناة أو `PlatformViewController` أو نوع من `dart:io`، أو يرث منها، يُرفض أياً كان اسم الوصول. وتعليقات `// ignore:` و`ignore_for_file:` ممنوعة في ملفات الضيف. والحدود عبر أي سلسلة import/export/part ومنها الاستيراد الشرطي: لا `core/storage` ولا `core/sync` ولا `core/api`، و**قائمة سماح** للحزم ومكتبات `dart:`، ومنع واجهات SDK مثل `NetworkImage` و`Image.network` و`MethodChannel` و`HttpOverrides` و`SystemChannels` و`Clipboard`. والضمان النهائي اختبارات FE-06 وقت التشغيل.
2. **سلامة الـ URI** في كل الحزم المحلية: ثابت (لا استيفاء)، والمخطط `package:` أو `dart:` أو نسبي فقط، والملف موجود، ولا روابط رمزية.
3. **لا استعادة حالة:** `restorationScopeId` و`restorationId` و`restorationManager` و`rootBucket` و`RestorationManager` و`RestorationBucket` و`Restorable*`. ومعها `MainActivity.shouldRestoreAndSaveState() = false` على Android، ولا `restorationIdentifier` في iOS.
4. **قائمة المنع** من `docs/security/package-denylist.txt` (المصدر الواحد، tech-lead): أنماط pub على ملفات القفل والاستيرادات، وmaven على `android/app/gradle.lockfile`، وcocoapods على `ios/Podfile.lock`، إن وُجدت.
5. تطابق إصدار Flutter.
6. إعداد المنصتين (بعد إزالة تعليقات XML وKotlin): الأذونات، وإزالة AD_ID، والنسخ الاحتياطي، والرجوع التنبئي، وminSdk، وR8، وحارس التوقيع، وهدف iOS، وغياب `UIBackgroundModes`، و`PrivacyInfo.xcprivacy` دون تتبع ومضاف إلى Resources.

`tool/bin/check_android_manifest.dart` يفحص كل manifest **مدمج** نهائي لكل نسخة بناء بعد البناء، بشروط privacy-officer (ملحق ج): الإذنان فقط، والاستثناء الوحيد `<applicationId>.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` بمستوى signature، و`applicationId` يُقرأ فعلياً من `output-metadata.json` لكل نسخة. ويُرفض أي إذن يعرّفه تطبيق آخر، وAD_ID صراحة، وأي إذن أو `<permission>` جديد برسالة تحيل إلى privacy-officer. ومعه قائمة سماح للمكوّنات (`<service>` و`<receiver>` و`<provider>`).

## ملفات القفل
- `pubspec.lock` و`packages/core/pubspec.lock` و`tool/pubspec.lock` ملتزمة، وكلها تُحلّ بـ `--enforce-lockfile` في CI. قفل core يجب أن يطابق إصدارات قفل app (فحص `core-lock`). لتحديثه: `cp pubspec.lock packages/core/pubspec.lock && (cd packages/core && flutter pub get)`.

## ملفات القفل الأصلية (TL-03)
- **Gradle:** القفل مفعّل على `*RuntimeClasspath` و`*CompileClasspath` فقط (ما يُشحن ويُترجم)، لا على أدوات البناء مثل `androidLintTool` و`unified-test-platform` (المراجعة الثالثة ج4). و`android/app/gradle.lockfile` مولّد بـ `cd android && ./gradlew :app:dependencies --write-locks` وملتزم. يُعاد توليده عند أي تغيير في Flutter أو AGP أو Kotlin، ويفحصه `check_architecture` بأنماط maven.
- **CocoaPods:** يُلتزم `ios/Podfile.lock` بعد أول `pod install` على Mac. لا توجد pods اليوم (لا حزم أصلية).

## الاتجاه
عمودي فقط على المنصتين (`screenOrientation="portrait"`، و`UISupportedInterfaceOrientations`). قرار مؤقت على مستوى التطبيق حتى يؤكده ux-designer (مراجعة FE-01 ت8).

## الكردية (`ckb`) لاحقاً
أضف `packages/core/lib/l10n/arb/app_ckb.arb` ثم `flutter gen-l10n` في `packages/core`، ومفوّضاً مخصصاً لترجمات Material/Cupertino (ADR-001 س12).
