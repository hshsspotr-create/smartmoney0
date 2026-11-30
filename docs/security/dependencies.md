# سياسة التبعيات وسجل الحزم المعتمدة (TL-03)

| البند | القيمة |
|---|---|
| الحالة | **سارية** (tech-lead). معايير المراجعة والسجل وفحوص CI منفّذة لـ pub وmaven وnpm وosv. يبقى مفتوحاً فحص أطر iOS عبر SPM فقط (البند 6) |
| التاريخ | 2026-11-30 |
| المالك | tech-lead |
| المراجع | `docs/architecture/adr-000-stack.md` البند 6 (قائمة المنع)، و`tasks-lesson-001.md` (TL-03)، و`docs/reviews/2026-11-29-foundation-be01-tl02.md` (م4) |
| يحجب | FE-01 وBE-01: **رُفع الحجب**. وما بقي (SPM في iOS) لا يحجب الدمج، ويحجب أول بناء iOS للتجريبي |

> لا تدخل حزمة إلى `app/` أو `parent-dashboard/` أو `backend/` قبل تسجيلها هنا باعتماد tech-lead. وهذا يشمل الحزم الانتقالية الجديدة التي تظهر في ملف القفل. وتغيير الإصدار الرئيسي (major) لحزمة معتمدة يُعامل كحزمة جديدة.

## 1. معايير المراجعة

| # | المعيار | الحد |
|---|---|---|
| ت1 | الصيانة | آخر إصدار خلال 12 شهراً، أو حزمة مستقرة صغيرة دون تبعيات من ناشر موثوق (استثناء يُذكر سببه في السجل) |
| ت2 | الترخيص | MIT، أو BSD-2/3-Clause، أو Apache-2.0، أو ISC، أو 0BSD، أو BlueOak-1.0.0، وOFL للخطوط. لا GPL ولا AGPL ولا LGPL في التطبيق، ولا ترخيص غير معروف |
| ت3 | الشبكة | لا اتصال شبكة غير مبرر. في تطبيق الطفل لا شبكة إطلاقاً خارج `core/api` |
| ت4 | جمع البيانات | لا تحليلات، ولا تقارير أعطال، ولا معرّفات إعلانية، ولا telemetry. ولا شيء من قائمة المنع في ADR-000 البند 6 |
| ت5 | الحجم والتبعيات الانتقالية | يُسجّل عددها. وفي التطبيق يُقاس أثرها على الحجم (ميزانية 15MB) |
| ت6 | المصدر | من السجل الرسمي فقط: pub.dev، أو registry.npmjs.org. لا تبعيات git ولا روابط مباشرة، والقفل يُلتزم دائماً |
| ت7 | سكربتات التثبيت | لا `postinstall` في npm إلا بموافقة صريحة. CI يستخدم `npm ci --ignore-scripts` |
| ت8 | الناشر | ناشر موثّق على pub.dev، أو مشروع معروف بأكثر من مشرف، أو استثناء مبرّر |
| ت9 | الثغرات المعروفة | لا ثغرة معروفة في الإصدار المقفل. يفحصها `osv-scanner` في CI على كل ملف قفل ملتزم: `pubspec.lock`، و`package-lock.json`، و`gradle.lockfile` (Android)، و`Podfile.lock` (iOS). على كل طلب دمج وكل دفع إلى `main` (دون مرشّح مسارات، لأنه فحص إلزامي)، وأسبوعياً. ويُضاف `npm audit` للخادم |
| ت10 | قائمة المنع | الاسم لا يطابق أي نمط في `docs/security/package-denylist.txt` (المصدر الواحد، ADR-000 البند 6). يشمل ذلك الحزم الانتقالية والتبعيات الأصلية المحلولة في Gradle وCocoaPods |

## 2. الإجراء

1. المطوّر يقترح الحزمة في طلب الدمج، ويذكر سببها والبديل دون حزمة.
2. tech-lead يراجعها مقابل ت1-ت8، ويسجّلها في البند 4 بالإصدار المثبّت ونتيجة كل معيار.
3. ملف القفل (`pubspec.lock` أو `package-lock.json`) يُلتزم مع الحزمة. CI يرفض أي تعارض (`--enforce-lockfile` و`npm ci`).
4. التحديثات الأمنية الطفيفة (patch) لحزمة معتمدة لا تحتاج مراجعة جديدة. يكفي أن تنجح فحوص CI ويُحدَّث الإصدار في السجل.

## 3. مهلة إصلاح الثغرات

حرجة: 7 أيام. عالية: 30 يوماً. متوسطة: في الإصدار التالي.

في CI: `osv-scanner` (`.github/workflows/dependencies.yml`) يُفشل الفحص على **أي** ثغرة معروفة، و`npm audit --audit-level=high` في `backend.yml`. الاستثناء الوحيد: سطر في `osv-scanner.toml` بجذر المستودع (`[[IgnoredVulns]]` مع `id` و`reason` و`ignoreUntil` لا تتجاوز المهلة أعلاه). يملكه tech-lead (CODEOWNERS)، ولا يُستخدم لثغرة حرجة في حزمة إنتاج.

## 4. السجل

### 4.1 تطبيق الطفل (`app/` و`app/packages/core/`)، FE-01

**Flutter 3.50.1** (stable، Dart 3.14.0)، صدر في 2026-11-20. **معتمد.** مثبّت في `app/.flutter-version`، ويثبّته CI من الأرشيف الرسمي مع تحقق SHA-256 (`.github/workflows/app.yml`)، ويُعطّل telemetry أداة Flutter وDart في CI. **على كل مطوّر تشغيل `flutter --disable-analytics` و`dart --disable-analytics` محلياً** (telemetry الأداة لا تدخل التطبيق، لكنها تجمع بيانات عن بيئة التطوير).

**المباشرة:**

| الحزمة | الإصدار | الناشر | الترخيص | آخر إصدار | الشبكة/البيانات | القرار |
|---|---|---|---|---|---|---|
| `flutter_riverpod` | 3.5.0 | dash-overflow.net (موثّق) | MIT | 2026-11-06 | لا (فحصت `lib/`: لا `dart:io` ولا HttpClient) | **معتمد** (ADR-000 البند 1) |
| `go_router` | 18.1.4 | flutter.dev | BSD-3-Clause | 2026-11-09 | لا. ذكر «analytics» في تعليق توثيق فقط | **معتمد** (ADR-000 البند 1) |
| `material_ui` | 1.11.1 | flutter.dev | BSD-3-Clause | 2026-11-16 | لا. `dart:io` لـ `Platform` فقط، و`NetworkImage` في تعليق | **معتمد** (انتقلت إليها مكتبة Material منذ Flutter 3.47) |
| `cupertino_ui` | 1.1.7 | flutter.dev | BSD-3-Clause | 2026-11-16 | لا | **معتمد** (ترجمات Cupertino، ADR-001 س12) |
| `intl` | 0.20.3 | dart.dev | BSD-3-Clause | 2026-06-25 | لا. `dart:io` لقراءة ملفات محلية في الوضع المستقل فقط، ولا يُستخدم في التطبيق | **معتمد** (يجب أن يوافق قيد `flutter_localizations`) |
| `flutter_localizations`، `flutter_test` | SDK | Flutter | BSD-3-Clause | مع SDK | لا | **معتمد** |
| `flutter_lints` | 6.0.0 | flutter.dev | BSD-3-Clause | تطوير فقط | لا يدخل الحزمة | **معتمد** |
| `analyzer` | ^14.7.0 (الأحدث 14.7.0، 2026-10-29) | tools.dart.dev (موثّق) | BSD-3-Clause | 2026-10-29 | أداة تحليل ساكن، لا تدخل الحزمة. 12 تبعية مباشرة، كلها من dart.dev | **معتمد بشروط** (مراجعة FE-01 م1 وم5): (1) في **حزمة أدوات منفصلة** `app/tool/pubspec.yaml` مع `publish_to: none`، لا في `dev_dependencies` للتطبيق، حتى لا تدخل تبعياته في حل `app/pubspec.lock` ولا تتعارض مع قيود Flutter SDK. (2) `app/tool/pubspec.lock` يُلتزم، ويفحصه `osv-scanner` وقائمة المنع. (3) الإصدار يوافق Dart 3.14 في Flutter 3.50.1. (4) يُستخدم لقراءة الاستيرادات فقط (`parseString` و`directives`) |

**الانتقالية** (من `app/pubspec.lock`: 41 حزمة: 35 من pub.dev، و5 من SDK، وحزمة مسار واحدة هي `core`):

| الحزمة | الإصدار | تأتي مع | الترخيص | ملاحظة | القرار |
|---|---|---|---|---|---|
| `riverpod` | 3.5.0 | flutter_riverpod | MIT | يستورد `test_api` في `framework.dart` لتكامل الاختبارات. لا شبكة. أثره على الحجم يُراقب في FE-01 | **معتمد** |
| `uuid` | 4.6.0 | riverpod | MIT | ناشر موثّق (yuli.dev)، لا شبكة. يولّد معرّفات داخلية لـ riverpod. **لا يُستخدم مباشرة لمعرّفات تخص الطفل** دون مراجعة (معرّفات الخادم يولّدها الخادم) | **معتمد** |
| `crypto` | 3.0.8 | uuid | BSD-3-Clause | dart.dev، دون تبعيات. **لا يُستخدم للتشفير المحلي في FE-11**: هو للتجزئة فقط، والتشفير AES-GCM عبر مكتبة تُراجع في FE-11 | **معتمد** |
| `fixnum` | 1.1.1 | uuid | BSD-3-Clause | آخر إصدار 2024-10، أقدم من 12 شهراً. **استثناء ت1**: dart.dev، ودون تبعيات، ومستقرة | **معتمد باستثناء** |
| `logging` | 1.3.0 | go_router | BSD-3-Clause | آخر إصدار 2024-10. **استثناء ت1** للسبب نفسه. لا يكتب سجلات إلا إن أُضيف مستمع، و**ممنوع إضافة مستمع يكتب إلى التخزين أو الشبكة** | **معتمد باستثناء** |
| `state_notifier` | 1.0.0 | riverpod | MIT | آخر إصدار 2023-08. **استثناء ت1**: مؤلف riverpod نفسه، وملف واحد صغير، ودون تبعيات غير `meta` | **معتمد باستثناء** |
| `listen` | 1.0.1 | riverpod | BSD-3-Clause | flutter.dev، 2026-07 | **معتمد** |
| `meta`، `collection`، `async`، `clock`، `stack_trace`، `path`، `characters`، `material_color_utilities`، `vector_math`، `source_span`، `string_scanner`، `term_glyph`، `boolean_selector`، `stream_channel`، `matcher`، `test_api`، `fake_async`، `leak_tracker*`، `vm_service`، `lints`، `sky_engine`، `flutter_web_plugins` | كما في القفل | Flutter وriverpod | BSD-3-Clause أو MIT | حزم dart.dev وflutter.dev الأساسية. ما يخص الاختبار منها لا يدخل حزمة الإصدار | **معتمد** |

**النتيجة:** لا شيء من قائمة المنع (ويفحصه حزمة الأدوات `app/tool` (`hassalati_tool`) آلياً في `pubspec.lock`). لا حزمة تتصل بالشبكة. التراخيص كلها BSD-3-Clause أو MIT.

### 4.2 الخادم (`backend/`)، BE-01

**Node.js 22 LTS** (`backend/.nvmrc`، و`engines: >=22.13.0 <23`). **معتمد.**

| الحزمة | الإصدار | النوع | الترخيص | صدر | المشرفون | ملاحظة | القرار |
|---|---|---|---|---|---|---|---|
| `fastify` | 5.12.8 | إنتاج | MIT | 2026-11-02 | 5 (مؤسسة OpenJS) | ADR-000 البند 3. لا telemetry | **معتمد** |
| `pino` | 10.4.0 | إنتاج | MIT | 2026-10-02 | 4 | المسجّل. الحجب بقائمة سماح في `backend/src/logger.ts` (ب8). **ممنوع إضافة pino transport يرسل السجلات إلى خدمة خارجية** دون ADR ومراجعة privacy-officer | **معتمد** |
| `typescript` | 6.0.3 | تطوير | Apache-2.0 | 2026-04-16 | 7 (Microsoft) | الأحدث 7.0.2 (المترجم الجديد). الترقية إلى 7 طلب دمج مستقل يُراجع | **معتمد** |
| `eslint` | 10.16.0 | تطوير | MIT | 2026-11-27 | مؤسسة OpenJS | | **معتمد** |
| `@eslint/js` | 10.0.1 | تطوير | MIT | 2026-02-06 | eslint | | **معتمد** |
| `typescript-eslint` | 8.74.0 | تطوير | MIT | 2026-11-23 | | | **معتمد** |
| `yaml` | 2.9.1 | تطوير | ISC | 2026-09-11 | مشرف واحد | لاختبار `openapi.yaml` فقط. مشرف واحد مقبول لأنها أداة تطوير لا تدخل الإنتاج، ودون تبعيات | **معتمد** |
| `@types/node` | 22.20.7 | تطوير | MIT | 2026-11-25 | DefinitelyTyped | يطابق Node 22، ولا يُرقّى قبل ترقية Node | **معتمد** |

**ملف القفل** (`backend/package-lock.json`): 152 حزمة (54 إنتاج و98 تطوير). كلها من `registry.npmjs.org`. لا سكربتات تثبيت (`hasInstallScript`: لا شيء). التراخيص كلها: MIT (116)، وApache-2.0 (13)، وISC (8)، وBSD-3-Clause (7)، وBSD-2-Clause (6)، وBlueOak-1.0.0 (2). وتراخيص حزم الإنتاج MIT وBSD-3-Clause وISC فقط. `npm audit` على كل الحزم: 0 ثغرات (2026-11-30).

### 4.3 أدوات CI والتطوير (لا تدخل التطبيق ولا الخادم)

| الأداة | الإصدار | التثبيت | القرار |
|---|---|---|---|
| `actions/checkout` | v6.1.0، `d23441a48e516b6c34aea4fa41551a30e30af803` | مثبّت على SHA تحقق منه tech-lead عبر `git ls-remote` | **معتمد** |
| osv-scanner | 2.7.1 | ملف ثنائي رسمي مع SHA-256 من `osv-scanner_SHA256SUMS` (`dependencies.yml`) | **معتمد** (Apache-2.0، Google) |
| `actions/upload-artifact` | v7.0.2، `cf430e030ddbb5b0abf93d22962f4752f3646cd9` | مثبّت على SHA تحقق منه tech-lead في 2026-11-30 عبر `git ls-remote` وجلب الالتزام. في `ios-build.yml` فقط، لرفع تقرير الحجم وملفات القفل (لا التطبيق) | **معتمد** |
| Flutter SDK لـ macOS arm64 | 3.50.1 | أرشيف رسمي مع SHA-256 `872883d4…c715` (`ios-build.yml`) | **معتمد** |
| `actions/setup-node` | v7.1.0، `949feb2413d6458794dcd2491c4babbbce0c15c1` | مثبّت على SHA تحقق منه tech-lead في 2026-11-30. التغيير الكاسر في v7 خاص بـ `registry-url` ولا نستخدمه | **معتمد** |
| gitleaks | 8.30.1 | أرشيف رسمي مع SHA-256 (`secrets-scan.yml`) | **معتمد** (MIT) |
| Flutter SDK | 3.50.1 | أرشيف رسمي مع SHA-256 (`app.yml`) | **معتمد** |

لا actions من أطراف ثالثة غير `actions/*`. أي action جديد يُثبّت على SHA ويُسجّل هنا.

## 5. تعليمات للمطوّرين

- **frontend-dev وparent-dashboard-dev:**
  - لا تضف إلى `pubspec.yaml` حزمة غير مسجّلة هنا.
  - التشفير المحلي (FE-11) يحتاج مكتبة تُراجع قبل البدء، ولا يُستخدم `crypto` بديلاً عنها.
  - أي حزمة فيها كود أصلي (plugin) تحتاج أيضاً مراجعة أذوناتها وأثرها على `PrivacyInfo.xcprivacy`.
- **backend-dev:**
  - لا تضف حزمة إنتاج دون تسجيل.
  - مكتبات `pg` و`node-pg-migrate` و`pg-boss` وعميل KMS، المطلوبة في BE-02 وما بعدها، تُقترح بطلب دمج يُراجع قبل الاستخدام.
  - لا `postinstall`.

## 6. حالة TL-03 (آخر تحديث 2026-11-30)

| البند | الحالة |
|---|---|
| قائمة المنع: مصدر واحد | **منفّذ**: `docs/security/package-denylist.txt` (82 نمط pub، و38 maven، و38 cocoapods، و11 npm). كل الفحوص تقرؤها بالقواعد نفسها: الاسم كاملاً، ودون حساسية لحالة الأحرف، وأي سطر بصيغة خاطئة يُفشل الفحص |
| قائمة المنع على `pubspec.lock` (app وcore وapp/tool وparent-dashboard) | **منفّذ** في `app/tool` (`hassalati_tool`)، ويقرأ `package-denylist.txt`. يعمل في `app.yml` |
| قائمة المنع على `gradle.lockfile` (أنماط maven) | **منفّذ ويعمل**: `app/android/app/gradle.lockfile` ملتزم، ويفحصه `app/tool`. ورفض qa-tester `play-services-ads` فيه (`docs/qa/2026-11-30-foundation.md` الحالة A18) |
| قائمة المنع على `Podfile.lock` (أنماط cocoapods) | **منفّذ في الفحص، وينتظر الملف**. `app/tool` يفحص `ios/Podfile.lock` إن وُجد. لا `Podfile.lock` بعد: يظهر عند أول تشغيل لـ `ios-build` يُنشئه، ويرفعه artifact ليلتزمه frontend-dev |
| قائمة المنع على `package-lock.json` (أنماط npm) | **منفّذ (أُغلق Q1، 2026-11-30)**: `scripts/security/check-npm-denylist.mjs` (Node دون تبعيات) يفحص كل `package-lock.json` و`npm-shrinkwrap.json` ملتزم: كل مفاتيح `packages` ومنها المتداخلة والنطاقات، والحقل `name` للأسماء المستعارة، وتبعيات الجذر المعلنة، وشجرة lockfileVersion 1. يعمل **دائماً** في المهمة الإلزامية `backend-ci`، دون شرط المسار، مع اختبار الانحدار `test-npm-denylist.mjs` (40 حالة). وحالة qa-tester نفسها، أي إضافة `@sentry/node` إلى نسخة من القفل، تُرفض الآن بذكر سطر القاعدة (185) |
| فحص الـ manifest المدمج في Android (الأذونات وإزالة AD_ID) | **منفّذ** في `app/tool/bin/check_android_manifest.dart`، ويعمل في `app.yml` عبر `ci.sh --android`. والاستثناء الوحيد ADR-001 إ18 |
| `npm audit` على الخادم | **منفّذ** في `backend.yml` (`--audit-level=high`) |
| `osv-scanner` على كل ملفات القفل في كل طلب دمج وأسبوعياً | **منفّذ** في `.github/workflows/dependencies.yml` (osv-scanner 2.7.1 مع تحقق SHA-256، وissue عند فشل الفحص الأسبوعي أو إلغائه). **أول تشغيل فعلي في 2026-11-30**، شغّله qa-tester بالأمر نفسه الذي في الـ workflow بعد إتاحة `api.osv.dev`: **0 ثغرات** على الأقفال الملتزمة الخمسة، **314 حزمة** (gradle 58، وcore 31، وapp 41، وapp/tool 38، وnpm 146) (`docs/qa/2026-11-30-foundation.md` الحالة D1). `app/packages/core/pubspec.lock` **ملتزم** ويُفحص |
| فحص `PrivacyInfo.xcprivacy` وغياب `UIBackgroundModes` في iOS | **منفّذ في `ios-build.yml`** (يدوي، على Runner.app المبني). والفحص في المصدر في `app/tool`. ولم يُشغّل بعد على GitHub |
| أطر التتبع في iOS (CocoaPods أو Swift Package Manager) | **مفتوح جزئياً**: أنماط cocoapods جاهزة، وتُطبّق عند وجود `Podfile.lock`. أما `Package.resolved` (SPM) فلا يفحصه شيء بعد. **المالك:** tech-lead مع frontend-dev، **الموعد:** قبل أول بناء iOS للتجريبي |
