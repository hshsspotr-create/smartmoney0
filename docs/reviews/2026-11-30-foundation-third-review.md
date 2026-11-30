# مراجعة ثالثة: إصلاحات ما بعد المراجعة الثانية

| البند | القيمة |
|---|---|
| المراجع | code-reviewer |
| التاريخ | 2026-11-30 |
| الفرع | `foundation/lesson-001` |
| النطاق | `267fd5f..87cb9f8`: `9ab0a31` و`2b8e5a4` (وثائق قرار)، و`36514e7` (BE-01)، و`391fc27` (CI)، و`87cb9f8` (FE-01) |
| التقرير السابق | `docs/reviews/2026-11-30-foundation-rereview.md` (معتمد مع ملاحظات) |
| **الحالة** | **معتمد مع ملاحظات**. لا ملاحظة حرجة مفتوحة، فيمكن الانتقال إلى qa-tester. وتوجد ثلاث ملاحظات مهمة: ج3 وج4 تُغلقان قبل الدمج في `main`، وFE-م6 قبل بدء FE-06 |

## ملخص

| | العدد |
|---|---|
| ملاحظات مهمة سابقة (ج1، ج2، FE-م6) | 3: أُغلقت 2، و**FE-م6 ما زالت مفتوحة جزئياً** (تجاوز جديد) |
| تحسينات سابقة (ت1-ت6) | 6، وأُغلقت كلها |
| ملاحظات جديدة: حرج / مهم / تحسين | 0 / 2 / 5 |

## ما شُغّل

| الفحص | النتيجة |
|---|---|
| `npm test` (backend) | 69 اختباراً، كلها ناجحة |
| `npm run lint` و`npm run typecheck` | نظيفان |
| `bash tool/ci.sh` (app، Flutter 3.50.1) | `CI: OK`، وفيه 3 اختبارات للتطبيق و71 اختباراً لـ tool |
| `ANDROID_HOME=… bash tool/ci.sh --android` | `CI: OK`: بُني AAB الإصدار بتوقيع debug، ونجح فحص الـ manifest المدمج (`processReleaseManifest/AndroidManifest.xml`). الرموز كُتبت في الـ scratchpad |
| `test-check-forbidden-files.sh` | 212 ناجحاً، 0 فاشل |
| `test-changed-paths.sh` | 12 ناجحاً، 0 فاشل |
| `test-gitleaks-config.sh` (gitleaks من الـ scratchpad) | 17 ناجحاً، 0 فاشل |
| حارس التوقيع: `./gradlew --offline -m` دون متغيرات التوقيع | `:app:assemble` و`build` و`:app:bundle` رُفضت كلها برسالة الحارس. و`assembleDebug` و`testDebugUnitTest` و`lint` مرت |
| `osv-scanner` | **لم يُشغّل**: الأداة غير مثبتة في البيئة، ولم أنزّلها. انظر ج4 |

تجارب التجاوز كلها في الـ scratchpad خارج المستودع. شجرة العمل بعد التشغيل لا تحوي تغييراً من عملي. ظهر فيها ملفان غير ملتزمين أثناء المراجعة، هما `.github/workflows/ios-build.yml` و`docs/architecture/size/README.md`، ويبدو أن وكيلاً آخر يعمل عليهما بالتوازي. لم أراجعهما، فهما خارج النطاق.

## حالة الملاحظات السابقة

| # | الملاحظة | الحالة | الدليل |
|---|---|---|---|
| ج1 | تجاوز قائمة السماح عبر `setBindings` | **مغلقة** | `logger.ts`: `setBindings` مرقّع على الجذر بـ `writable: false` ويرثه كل فرع. أعدت `rr/sb2.mjs` فلم يظهر `nickname` ولا `phone` في `request_completed` ولا في سطر `onResponse`. وجرّبت أيضاً: إعادة تعيين `child.setBindings` (رمى `TypeError`)، و`child({}, { msgPrefix, formatters, redact })` (تُحذف الخيارات)، و`reqId` بكائن له `toString` (صار `[redacted]`). ويبقى تجاوز متعمّد واحد هو استدعاء `Object.getPrototypeOf(root).setBindings.call(...)` مباشرة، وهذا ليس خطأً عرضياً بل التفاف مقصود، فمكانه مراجعة الكود لا المسجّل. وأُضيف اختباران: `request.log.setBindings`، والجذر مع الفرع وفرع الفرع |
| ج2 | الفحوص الإلزامية مع `paths` | **مغلقة** (وانظر ج3) | حُذف `paths:` من الـ workflows الثلاثة. `app-ci` و`backend-ci` يحسبان الملفات المتغيرة بسكربت محلي دون action طرف ثالث، ويتخطيان الخطوات الثقيلة بشرط، فتنجح المهمة دائماً. `osv-scan` يعمل دائماً، وأُضيف إلى البند 9.1. والسكربت يميل إلى التشغيل في كل حالة غير مؤكدة (حدث آخر، أو SHA مفقود أو صفري)، ويستخدم ثلاث نقاط في طلبات الدمج. و`fetch-depth: 0` يضمن وجود الالتزامين. وإن فشل `git diff` تفشل المهمة ولا تُتخطى |
| FE-م6 | `dart:ui` في قائمة سماح الضيف | **مفتوحة (جزئياً)** | أُزيل `dart:ui` من القائمة، ومُنعت 13 رمزاً. وملفي `rr/repo/app/lib/guest/n1.dart` يُكشف الآن بثلاث مخالفات. **لكن** وجدت تجاوزاً آخر يمر من الفحص ومن `flutter analyze` معاً. التفصيل تحت هذا الجدول |
| ت1 | قيم الحقول المسموحة | **مغلقة** | `route` من القوالب المسجّلة في `onRoute` فقط، و`errorType` من قائمة مغلقة (والاسم المخصص يصير `OtherError`)، و`errorCode` لا يقبل 5 أرقام متتالية. وحُذف `host` و`port`. انظر ت10 لبقية صغيرة |
| ت2 | حارس التوقيع مربوط باسم المهمة | **مغلقة** | صار الحارس في `gradle.taskGraph.whenReady` على مهام المشروع التي في اسمها `Release`، وجربته بالتشغيل الجاف (انظر الجدول السابق). ومعه دفاع ثانٍ: `signingConfig = null` دون ملف ودون العلم |
| ت3 | CODEOWNERS يحمي `ci.sh` وحده | **مغلقة** | `/app/tool/` كاملاً. انظر ت7 وت8 |
| ت4 | أخطاء وقت الاستيراد تسبق المعالجات | **مغلقة** | `src/main.ts` يثبّت المعالجات ثم يحمّل `server.js` بـ `await import`. نسخت `dist` إلى الـ scratchpad وجعلت `app.js` يرمي عند التقييم `RangeError` فيه هاتف واسم: خرج `{"errorType":"RangeError","errorCode":"ERR_X","msg":"process_crashed"}` برمز الخروج 1، ولا شيء في stderr. ونجح أيضاً خطأ الربط (تصدير ناقص، `SyntaxError`) والرفض بقيمة نصية. و`start` و`dev` واختبار الإقلاع تشير إلى `main.js`، ولا مرجع آخر إلى `server.js` |
| ت5 | أسماء ملفات طرفية | **مغلقة** | `x.jks ` و`x.jks.` يُرفضان، والاسم الذي فيه سطر جديد يُطبع في سطر واحد (`$'a\nb.jks'`). انظر ت9 |
| ت6 | core دون قفل | **مغلقة** | `packages/core/pubspec.lock` ملتزم ويُحلّ بـ `--enforce-lockfile`، وفحص `core-lock` يقارن الإصدارات بقفل التطبيق. التعبير النمطي في `readLockVersions` لا يعبر إلى مدخل تالٍ، لأن أسطر المدخل التالي مسافتها البادئة اثنتان لا أربع. وقسم `sdks:` لا يطابق. وملف القفل يفحصه osv-scanner أيضاً (`git ls-files '*pubspec.lock'` يشمل المجلدات الفرعية) |

#### تفصيل FE-م6 (ما بقي مفتوحاً)
- **الملف:** `app/tool/lib/checks/architecture_checks.dart` الأسطر 68-104 (`guestForbiddenIdentifiers`).
- **الإثبات:** هذا الملف في `lib/guest/` يمر من `check_architecture` (`OK: لا مخالفات معمارية`)، ومن `flutter analyze` (`No issues found!`):
  ```dart
  import 'package:flutter/services.dart';

  Future<void> saveGuestProgress() async {
    // ignore: invalid_use_of_protected_member
    final m = ServicesBinding.instance.createBinaryMessenger();
    await m.send('plugins.flutter.io/shared_preferences', ByteData(8));
  }
  ```
  `createBinaryMessenger()` يعيد `BinaryMessenger` كاملاً دون أن يُكتب اسم النوع، و`send` يخاطب أي قناة plugin. ودون سطر `ignore` يرفضه `flutter analyze` بتحذير `invalid_use_of_protected_member`، لكن سطراً واحداً يُسكته.
- **السبب الجذري:** قائمة منع بالأسماء تُتجاوز كلما وُجد طريق آخر إلى الكائن نفسه، مع الاستدلال على النوع.
- **الحل:**
  1. منع `createBinaryMessenger` و`ServicesBinding` و`PlatformViewsService` في ملفات الضيف، فالضيف لا يحتاج أياً منها.
  2. منع تعليقات `// ignore:` و`ignore_for_file:` في كل ملف يصل إليه الضيف، أو على الأقل لـ `invalid_use_of_protected_member`.
  3. وهو الأمتن: فحص بالأنواع المحلولة (`AnalysisContextCollection` من `analyzer`)، يرفض أي تعبير نوعه الثابت `BinaryMessenger` أو `PlatformDispatcher` أو `MethodChannel` أو فرع منها، أياً كان اسم الوصول إليه.
- **يُغلق قبل بدء FE-06**، كما في المراجعة السابقة. ليس حرجاً اليوم، لأنه لا يوجد كود ضيف حقيقي.

## ملاحظات جديدة

### حرج
لا يوجد.

### مهم

#### ج3. كاشف التغييرات لا يرى المسار القديم في إعادة التسمية، فيتخطى `app-ci` أو `backend-ci`
- **الملف:** `.github/scripts/changed-paths.sh` السطر 31 (`git … diff --name-only -z "$range"`).
- **السبب:** إعادة التسمية مفعّلة افتراضياً في `git diff` (`diff.renames`)، و`--name-only` يطبع المسار الجديد وحده. فطلب ينقل ملفاً من `app/` أو `backend/` إلى `docs/` لا يطابق النمط.
- **الإثبات (مستودع تجريبي):** `git mv app/tool/guard.dart docs/guard.dart` أعطى `relevant=false` لنمط app. ومع `--no-renames` يظهر المساران.
- **الأثر:** يُنقل ملف فحص أو اختبار من `app/tool/` أو `backend/test/` دون أن يعمل الفحص الإلزامي، فيُدمج الطلب. والدفع إلى `main` يتخطى أيضاً (`BEFORE..AFTER` بالمنطق نفسه)، فلا يُكتشف الكسر إلا في أول طلب لاحق يمس المجلد. وهذا الطلب نفسه قد يُعرض بالخطأ على أنه هو المسبب.
- **الحل:** `git -c core.quotePath=false diff --no-renames --name-only -z "$range"`، مع حالة في `test-changed-paths.sh` لنقل ملف من `app/` إلى `docs/`. **يُغلق قبل تفعيل حماية `main`.**

#### ج4. `gradle.lockfile` يقفل أدوات البناء، وفيها إصدارات لها ثغرات معروفة، فسيفشل `osv-scan` على كل طلب
- **الملفات:** `app/android/app/build.gradle.kts` السطر 50 (`lockAllConfigurations()`)، و`app/android/app/gradle.lockfile`، و`.github/workflows/dependencies.yml` السطور 50-60.
- **السبب:** `lockAllConfigurations()` يقفل كل إعدادات Gradle، ومنها مسارات أدوات لا تُشحن مع التطبيق: `androidLintTool` و`unified-test-platform-*`. وosv-scanner يقرأ كل سطر في الملف دون اعتبار للإعداد. وفي الملف مثلاً:
  - `io.netty:netty-codec-http2:4.1.93.Final` (`unified-test-platform-core`): متأثر بـ CVE-2023-44487 (HTTP/2 Rapid Reset، أُصلح في 4.1.100).
  - `io.netty:netty-codec-http:4.1.93.Final`: متأثر بـ CVE-2024-29025 (أُصلح في 4.1.108).
  - `io.netty:*:4.1.110.Final`: له إصلاحات لاحقة في 4.1.115 و4.1.118.
  - `org.apache.httpcomponents:httpclient:4.5.6` (`androidLintTool`): متأثر بـ CVE-2020-13956 (أُصلح في 4.5.13).
- **الأثر:** صار `osv-scan` فحصاً إلزامياً يعمل على كل طلب (ج2)، فإن فشل بسبب هذه الأسطر فلن يُدمج أي طلب، وسيُلجأ إلى التجاوز الإداري، وهذا ما يمنعه البند 9.2 القاعدة 1. **لم أتحقق بتشغيل osv-scanner** لأنه غير متاح في البيئة، لكن الإصدارات المذكورة ضمن نطاقات الثغرات المنشورة.
- **الحل (قرار tech-lead):**
  - (أ) **الموصى به:** قفل إعدادات ما يُشحن ويُترجم فقط، أي `*RuntimeClasspath` و`*CompileClasspath` لـ debug وprofile وrelease. مثلاً `configurations.matching { it.name.endsWith("RuntimeClasspath") || it.name.endsWith("CompileClasspath") }.configureEach { resolutionStrategy.activateDependencyLocking() }` بدل `lockAllConfigurations()`، ثم إعادة توليد القفل. وتُفحص قائمة المنع على الإعدادات نفسها.
  - (ب) أو استثناءات في `osv-scanner.toml` بسبب ومهلة لكل ثغرة في أدوات البناء. هذا أضعف، لأن القائمة ستكبر مع كل ترقية لـ AGP.
  - وفي الحالتين: تشغيل `osv-scan` مرة على الفرع قبل تفعيل حماية `main`، والتأكد من نجاحه. وملاحظة جانبية: الملف `osv-scanner.toml` الذي تذكره السياسة وCODEOWNERS غير موجود بعد، وهذا سليم ما دامت لا توجد استثناءات.
- **يُغلق قبل الدمج في `main`.**

### تحسين

- **ت7. تعليق رأس `CODEOWNERS` يناقض البند 9.1** (`.github/CODEOWNERS` الأسطر 1-3). يقول التعليق إن الملف «يتطلب تفعيل Require review from Code Owners»، بينما البند 9.1 يعطّله عمداً حتى ينضم عضو ثانٍ (القرار 13). **الاقتراح:** تحديث التعليق ليشير إلى 9.1 و9.3.
- **ت8. ضوابط أمنية خارج مسارات CODEOWNERS.** حارس التوقيع في `app/android/app/build.gradle.kts`، و`MainActivity.kt` (`shouldRestoreAndSaveState`)، و`AndroidManifest.xml` و`data_extraction_rules.xml`، و`ios/Runner/PrivacyInfo.xcprivacy`، كلها ضوابط ف4 وف5 وم3. صحيح أن فحوص `app/tool/` تتحقق من أغلبها، لكن الحارس في Gradle لا يتحقق منه أي فحص. **الاقتراح:** إضافتها إلى CODEOWNERS، أو إضافة فحص في `platform_checks.dart` يتحقق من وجود الحارس في `build.gradle.kts`.
- **ت9. نسخ احتياطية لملفات المفاتيح تمر** (`scripts/security/check-forbidden-files.sh` السطر 16). `k.jks.bak` و`k.jks~` و`upload.p12.old` تمر. **الاقتراح:** `\.(jks|keystore|p12|…)([.~][^/]*)?[[:space:].]*$`، مع حالات في الاختبار.
- **ت10. بقية من ت1** (`backend/src/logger.ts` الأسطر 62-63). `PREFIXED_CODE` يقبل أي كلمة بأحرف كبيرة بعد `ERR_`، فيمر `ERR_SARA`. و`SQLSTATE` يُفحص قبل `LONG_DIGITS`، فيمر أي رقم من 5 خانات مثل `96477`. هذه القيم من الكود لا من الطلب، فالخطر منخفض جداً. **الاقتراح:** فحص `LONG_DIGITS` قبل `SQLSTATE` مع السماح بـ SQLSTATE رقمي فقط إن جاء من خطأ عميل قاعدة البيانات، أو قائمة مغلقة لرموز المشروع.
- **ت11. حارس التوقيع يرفض `testReleaseUnitTest`** (`build.gradle.kts` السطر 29). أي مهمة اسمها فيه `Release` تُرفض، ومنها الاختبارات واللنت على release. هذا في الاتجاه الآمن، لكنه قد يدفع إلى ضبط `HASSALATI_ALLOW_DEBUG_SIGNING=1` عادةً. **الاقتراح:** حصر الشرط في مهام التغليف والتوقيع (`package*Release` و`sign*Release` و`bundle*Release`)، أو توثيق السلوك في `app/README.md`.

## تغييرات في المسارات المحمية (CODEOWNERS، البند 9.2 من secrets-policy.md)

تغيّرت هذه الملفات في `267fd5f..87cb9f8`، وراجعتها كلها:

| المسار المحمي | الملفات المتغيرة | الحكم |
|---|---|---|
| `/.github/` | `CODEOWNERS`، و`scripts/changed-paths.sh` (جديد)، و`workflows/app.yml` و`backend.yml` و`dependencies.yml` و`secrets-scan.yml` | سليمة، عدا ج3 في `changed-paths.sh`. لا صلاحيات جديدة (`contents: read`)، ولا actions جديدة، ولا تعبيرات `${{ }}` داخل `run` (القيم عبر `env`)، و`persist-credentials: false` باقٍ. `fetch-depth: 0` جديد في app وbackend، وهو للقراءة فقط |
| **`.github/CODEOWNERS` نفسه** | **تغيير في مسارات الملكية:** حُذف `/app/tool/ci.sh`، وأُضيف `/app/tool/` (توسيع)، وأُضيف `/docs/security/package-denylist.txt` (كان مغطى بـ `/docs/security/`). وأُضيف تعليق يوضح أن `/.github/` يشمل `scripts/`. **لا مسار أُزيل دون بديل أوسع منه، والمالك لم يتغير** | سليم. انظر ت7 وت8 |
| `/scripts/security/` | `check-forbidden-files.sh`، و`test-check-forbidden-files.sh`، و`test-changed-paths.sh` (جديد) | سليمة، والنمط صار أوسع لا أضيق. انظر ت9 |
| `/app/tool/` | `ci.sh`، و`lib/checks/architecture_checks.dart`، و`lib/checks/platform_checks.dart`، و`size/measure_android_size.sh`، و`test/architecture_test.dart`، و`test/platform_config_test.dart` | سليمة. الفحوص أقوى: منع `dart:ui`، و13 رمزاً، و`core-lock`، و`--enforce-lockfile` لـ core. **الاستثناء الوحيد الذي يُرخي فحصاً** هو قبول `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` (انظر القسم التالي). ويبقى FE-م6 |
| `/docs/security/` | `dependencies.md` (ت9)، و`secrets-policy.md` (البنود 6 و6.5 و9) | سليمة ومتسقة مع الـ workflows. البند 9.1 يعطّل «Require review from Code Owners» بقرار المؤسس 13، فصار هذا التقرير هو بديل مراجعة مالك الكود |
| `.gitleaks.toml`، و`.gitleaksignore`، و`osv-scanner.toml`، و`.githooks/`، و`.gitignore`، و`package-denylist.txt` | لم تتغير | - |

## ما راجعته في البنود المطلوبة ووجدته سليماً

- **حارس التوقيع (`gradle.taskGraph.whenReady`):**
  - `project.path` في الإغلاق يشير إلى `:app`، و`allTasks` إلى الرسم البياني. والتصفية بالبادئة `:app:` تمنع تأثر المشاريع الفرعية.
  - الرفض قبل تنفيذ أي مهمة، والتحذير يُطبع مرة واحدة مع العلم.
  - أثبت التشغيل الجاف رفض `assemble` و`build` و`bundle`.
  - والدفاع الثاني `signingConfig = null` يجعل مخرج release غير موقّع إن تجاوز أحد الحارس.
  - ملاحظتان صغيرتان: `whenReady` لا يتوافق مع configuration cache، وFlutter لا يفعّله اليوم. وانظر ت11.
- **قبول `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`:** التنفيذ صحيح وضيّق.
  - الاسم مبني من `package` في الـ manifest المدمج، وهو `org.smartmoney.hassalati` في البناء الفعلي، لا من نمط عام.
  - ولا يُقبل إلا إن وُجد `<permission>` بالاسم نفسه و`protectionLevel="signature"` بالضبط. أما `signature|privileged` أو `normal` فيُرفضان.
  - الاختبار يغطي الحالات الثلاث (signature، وnormal، وحزمة أخرى)، واختبار الـ manifest الحقيقي نجح بعد البناء.
  - و`<permission\b` يطابق أيضاً `<permission-group` و`<permission-tree`، لكنهما بلا `protectionLevel` فلا يُقبل بهما شيء.
  - **القرار نفسه** (هل يُقبل الإذن ضمن ف4) ينتظر tech-lead وprivacy-officer، ولم أحكم فيه.
- **`gradle.lockfile`:**
  - مولّد من Gradle، ولا تعديل يدوي ظاهر.
  - كل مجموعات الحزم فيه من androidx وAGP وKotlin وGoogle وأدوات معروفة، ولا شيء من قائمة المنع (فحص `banned-package` نجح).
  - `com.android.tools.analytics-library:*` مكتبة قياس داخلية في أداة lint لـ AGP (`androidLintTool`)، لا تُشحن في التطبيق ولا تجمع بيانات مستخدمين. لكن هذا مثال آخر على سبب حصر القفل في ما يُشحن (ج4).
  - الملف يغطي `:app` وحده، لا classpath إضافات Gradle (`settings.gradle.kts`). يُستحسن ذكر ذلك في البند 6 من TL-03.
- **قفل core وفحص `core-lock`:** سليمان (انظر ت6). ورسالة الخطأ تشرح طريقة التحديث، والطريقة نفسها في `app/README.md`.
- **`src/main.ts`:**
  - يستورد استيراداً ثابتاً `logger.js` و`process-handlers.js` فقط، وكلاهما بلا آثار جانبية عند التحميل.
  - المسجّل بمستوى `info` ثابت قبل قراءة الإعداد، وهذا صحيح لأن `fatal` أعلى منه.
  - وثبت بالتجربة أن أخطاء التقييم والربط والرفض في وقت الاستيراد تمر كلها على المعالج.
- **الخصوصية ورصيد المحاكاة:** لا جمع بيانات جديد، ولا مفاهيم مالية حقيقية، ولا SDK إعلاني أو تتبعي، ولا تبعيات npm أو pub جديدة. وتبعيات Gradle الجديدة في القفل هي ما يجلبه Flutter وAGP افتراضياً.
- **الأسرار:** لا أسرار في الفرق. البناء الفعلي وُقّع بمفتاح debug من البيئة، وخرجت الرموز خارج المستودع.
- **الأداء وإمكانية الوصول:** لا تغيير في الواجهات في هذا النطاق.

## شروط الانتقال والدمج

- **إلى qa-tester:** لا ملاحظة حرجة مفتوحة، فيمكن الانتقال الآن.
- **قبل الدمج في `main` وتفعيل حمايته:**
  - ج3 (tech-lead): `--no-renames` مع اختبار.
  - ج4 (tech-lead وfrontend-dev): حصر قفل Gradle أو إضافة استثناءات، ثم تشغيل `osv-scan` على الفرع حتى ينجح.
  - إعدادات GitHub في البند 9.1 (المؤسس).
- **قبل بدء FE-06:** FE-م6 (frontend-dev).
- **قرار معلّق:** قبول `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` ضمن ف4 (tech-lead وprivacy-officer).
- التحسينات ت7-ت11 غير ملزمة، ويُستحسن إغلاق ت7 وت8 مع ج3.
