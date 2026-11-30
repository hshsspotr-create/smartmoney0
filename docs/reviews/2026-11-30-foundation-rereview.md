# مراجعة ثانية: إصلاحات BE-01 وTL-02/TL-03 وFE-01

| البند | القيمة |
|---|---|
| المراجع | code-reviewer |
| التاريخ | 2026-11-30 |
| الفرع | `foundation/lesson-001` |
| التزامات الإصلاح | `f6eb5f5` (BE-01)، و`f89366b` (TL-02/TL-03 وCI)، و`097d654` (FE-01) |
| التقريران السابقان | `docs/reviews/2026-11-29-foundation-be01-tl02.md` (مرفوض)، و`docs/reviews/2026-11-30-fe01.md` (معتمد مع ملاحظات) |
| **الحالة** | **معتمد مع ملاحظات** (لا ملاحظة حرجة مفتوحة، فيمكن الانتقال إلى qa-tester. وتوجد ثلاث ملاحظات مهمة: ج1 وج2 تُغلقان قبل الدمج في `main`، وFE-م6 قبل بدء FE-06) |

## ملخص

| | العدد |
|---|---|
| ملاحظات حرجة ومهمة سابقة | 16 (ح1، ح2، م1-م7 في BE/TL، وم1-م7 في FE-01) |
| أُغلقت | **15** |
| مفتوحة | **1** (FE-م6، مغلقة جزئياً) |
| ملاحظات جديدة: حرج / مهم / تحسين | 0 / 2 / 6 |

الإصلاحات جيدة في مجملها، وأعدت تجارب التجاوز السابقة كلها ففشلت جميعها:
- لم يعد في السجلات أي تسريب من `{ err }` ولا من مسار Fastify الداخلي.
- كُشفت كل أسماء الملفات العربية، والتي فيها علامات اقتباس، والمكتوبة بأحرف كبيرة.
- كُشفت أشكال الاستيراد الخمسة، واستعادة الحالة عبر `restorationManager`.
- الجسم في DELETE وGET وOPTIONS يُرفض قبل وصوله إلى المعالج.

وتحققت من مجاميع SHA الثلاثة الجديدة في الـ workflows مقابل مصادرها الرسمية، وكلها مطابقة.

لكن وجدت تجاوزاً جديداً لقائمة السماح في السجلات عبر `setBindings` (ج1)، وتجاوزاً لحدود الضيف عبر `dart:ui` (FE-م6). ووجدت أن الفحوص الإلزامية مع مرشّحات المسارات ستمنع دمج أي طلب لا يمس `app/` و`backend/` معاً (ج2).

## ما شُغّل

| الفحص | النتيجة |
|---|---|
| `npm test` (backend) | 64 اختباراً، كلها ناجحة |
| `npm run lint` و`npm run typecheck` | نظيفان |
| `npm audit --omit=dev` | 0 ثغرات |
| `bash tool/ci.sh` (app، Flutter 3.50.1) | `CI: OK`، وفيه: pub get، وgen-l10n، والتنسيق، والفحوص المعمارية، وanalyze في app وcore وtool، وtest (3 + 58 اختباراً). شجرة العمل لم تتغير بعده |
| `scripts/security/test-check-forbidden-files.sh` | 174 ناجحاً، 0 فاشل |
| `scripts/security/test-gitleaks-config.sh` (gitleaks 8.30.1) | 17 ناجحاً، 0 فاشل |
| `actions/setup-node@949feb2…` مقابل `git ls-remote` | مطابق لـ `v7.1.0` |
| `FLUTTER_SHA256` مقابل `releases_linux.json` الرسمي | مطابق لـ 3.50.1 |
| `OSV_SHA256` مقابل `osv-scanner_SHA256SUMS` لـ v2.7.1 | مطابق |
| إعادة تجارب التجاوز (كلها في الـ scratchpad، خارج المستودع) | انظر الجدول التالي |
| بناء Android وiOS، وتشغيل الـ workflows على GitHub | لم يُشغّل: لا Android SDK ولا macOS ولا GitHub في البيئة (معروف) |

## حالة الملاحظات السابقة

### مراجعة BE-01 وTL-02 (`2026-11-29-foundation-be01-tl02.md`)

| # | الملاحظة | الحالة | الدليل |
|---|---|---|---|
| ح1 | تسريب رسالة الخطأ عبر `{ err }` دون رسالة | **مغلقة** | `sanitizeArgs` يصفّي الحقول قبل pino، ويمرّر `redacted_message` دائماً. أعدت تجاربي: `{err: Error}`، و`{err: {message}}`، و`{error}`، و`{msg}`، و`{message}`، والاستيفاء، و`Error` وحده، والمصفوفة، و`null`. كلها خرجت `redacted_message` دون أي قيمة. وأعدت مسار `reply.send` مرتين على خادم HTTP فعلي برابط `?phone=…&nickname=…`: خرج `FST_ERR_REP_ALREADY_SENT` في السجل دون الرابط، ولم يظهر `Sara` ولا `964770` في أي سطر. انظر ج1 لتجاوز آخر من نوع مختلف |
| ح2 | تجاوز فحص الملفات الممنوعة بأسماء غير ASCII | **مغلقة** | الأسماء تُقرأ بـ `-z` و`core.quotePath=false`، والمطابقة بـ `grep -zEi`. في مستودع تجريبي رُفضت 15 حالة، منها: `مفتاح.jks`، و`مجلد/حساب.P12`، و`a"b.p12`، والاسم الذي فيه tab، والاسم الذي فيه سطر جديد، و`UPLOAD.JKS`، و`Key.Properties`، و`secrets/x.txt`، و`prod.env`، و`a.tfstate.backup`. وذلك في أوضاع `--staged` و`--tracked` و`--history`. ومرّ `.env.example` كما يجب |
| م1 | الطلب يستطيع تعطيل فحص الأسرار | **مغلقة في المستودع** | الإعداد والسكربت يُقرآن من `BASE_SHA` ويُشغَّلان مع نسخة الطلب، ويجب أن ينجح الاثنان. و`.gitleaksignore` يُقرأ من الأساس فقط ويُحذف من شجرة العمل. وأُضيف `CODEOWNERS`، وحُذف الـ allowlist العام. **يبقى إجراء خارجي:** تفعيل «Require review from Code Owners» في GitHub، وهو مذكور في السياسة البند 9 |
| م2 | الفحص الأسبوعي قد لا يُنفَّذ | **مغلقة** | حُذفت خطوة `git fetch`، والمجموعة صارت تشمل `event_name`، ولا إلغاء إلا لطلبات الدمج، وشرط الإبلاغ `failure() \|\| cancelled()` |
| م3 | جسم DELETE يصل دون تحقق | **مغلقة** | خطّاف `onRequest` يرفض الجسم بـ 400 قبل تحليله. اختبرته على خادم HTTP فعلي بطلبات خام في الحالات التالية: DELETE مع Content-Length، وDELETE مع chunked، و`Content-Length: 00`، وGET وOPTIONS مع جسم. كلها 400، ولم يُستدعَ المعالج إلا لطلب DELETE دون جسم (200) |
| م4 | التبعيات لم يعتمدها tech-lead | **مغلقة** | `docs/security/dependencies.md` البند 4.2 يسجّل حزم الخادم كلها بإصداراتها، وهي تطابق `package.json` |
| م5 | CI الخادم غير مفعّل | **مغلقة** | `.github/workflows/backend.yml` موجود، و`setup-node` مثبّت على SHA تحققت منه، ويستخدم `npm ci --ignore-scripts`. انظر ج2 لمشكلة المسارات |
| م6 | حساسية حالة الأحرف ونقص أنماط `.gitignore` | **مغلقة** | `-i`، و`secrets/`، و`*.env`، و`*.tfstate.*`، وأصبحت مغطاة باختبار السكربت |
| م7 | الأخطاء غير الملتقطة تتجاوز المسجّل | **مغلقة** | `process-handlers.ts`: شغّلت ملف fixture الأعطال في الحالتين `exception` و`rejection`، فكان رمز الخروج 1، وخرج سطر `process_crashed` فيه النوع والرمز فقط، ولم يُكتب أي بايت إلى stderr. انظر ت4 |

### مراجعة FE-01 (`2026-11-30-fe01.md`)

| # | الملاحظة | الحالة | الدليل |
|---|---|---|---|
| م1 | تجاوز حدود الضيف بأشكال استيراد صالحة | **مغلقة** | صار الفحص يستخدم `package:analyzer` في حزمة `app/tool` المنفصلة. نسخت `app/` الحالي إلى الـ scratchpad وأضفت ملفات probe وprobe2 كلها، وهي: الاستيفاء الذي فيه `/*`، والنصوص المتجاورة، ومخطط `file://`، والمسار النسبي، و`@Deprecated` قبل الاستيراد. كُشفت كلها، وعددها 6 مخالفات guest-boundary، وأُبلغ عن مخطط `file:` في فحص `uri` أيضاً |
| م2 | الاستعادة عبر `RestorationManager`، وAndroid يحفظ افتراضياً | **مغلقة** | `MainActivity.shouldRestoreAndSaveState() = false` مع فحص مصدر يتحقق منه. وفي الرموز (لا في النص): `restorationManager` و`rootBucket` و`RestorationBucket` و`Restorable*`. وعلى iOS فحص يمنع `restorationIdentifier`. كُشف `r1.dart` (3 مخالفات) و`r2.dart` (الاستيفاء) |
| م3 | توقيع release بمفتاح debug بصمت | **مغلقة** | يرفض السكربت وGradle البناء دون `HASSALATI_SIGNING_PROPERTIES` إلا مع `HASSALATI_ALLOW_DEBUG_SIGNING=1`، ومع تحذير صريح. لكن الحارس في Gradle مربوط باسم المهمة (ت2) |
| م4 | لا workflow يشغّل `ci.sh` | **مغلقة** | `.github/workflows/app.yml` يثبّت Flutter من الأرشيف الرسمي مع SHA-256 (تحققت منه)، ويشغّل `ci.sh --android` بصلاحيات قراءة فقط. انظر ج2 |
| م5 | التبعيات لم تُعتمد | **مغلقة** | البند 4.1 يسجّل المباشرة والانتقالية، و`analyzer` معتمد بشروط ومعزول في `app/tool`، وقفل الأداة ملتزم ويُفحص. أما قفل Gradle وCocoaPods فمفتوح وموثّق في البند 6، ولا يُغلق FE-01 قبله |
| م6 | حدود الضيف قائمة منع، ولا تغطي شبكة SDK وقنواته | **مفتوحة (جزئياً)** | نُفّذت قائمة السماح للحزم ولمكتبات `dart:`، ومُنعت كل الرموز التي ذكرتها (`MethodChannel` و`NetworkImage` و`Image.network` و`HttpOverrides`...). **لكن** `dart:ui` في قائمة السماح، ومنه يصل الضيف إلى أي plugin أصلي دون أي رمز ممنوع. التفصيل تحت هذا الجدول |
| م7 | قائمة المنع ينقصها المشتريات والمعرّفات | **مغلقة** | المصدر الواحد `docs/security/package-denylist.txt`، يقرؤه الفحص ويرفض أي سطر بصيغة خاطئة. تحققت أن `in_app_purchase` و`purchases_flutter` و`flutter_stripe` و`android_id` و`platform_device_id` و`posthog_flutter` ممنوعة كلها |

#### تفصيل FE-م6 (ما بقي مفتوحاً)
- **الملف:** `app/tool/lib/checks/architecture_checks.dart` السطر 48 (`'dart:ui'` في `guestAllowedDartLibraries`)، والأسطر 68-89 (`guestForbiddenIdentifiers`).
- **الإثبات:** يمر الملف التالي في `lib/guest/` من الفحص (`OK: لا مخالفات معمارية`)، ويحلّله `flutter analyze` دون أخطاء:
  ```dart
  import 'dart:typed_data';
  import 'dart:ui';

  void saveGuestProgress() {
    PlatformDispatcher.instance.sendPlatformMessage(
      'plugins.flutter.io/shared_preferences', ByteData(8), (ByteData? reply) {});
  }
  ```
  `sendPlatformMessage` هي الطبقة التي يبني عليها `MethodChannel` نفسه، فهي تخاطب أي plugin تخزين أو شبكة مباشرة. ويمر أيضاً `WidgetsBinding.instance.platformDispatcher.sendPlatformMessage(...)` و`ServicesBinding.instance.channelBuffers` من `package:flutter`.
- **الحل:** إضافة `PlatformDispatcher` و`platformDispatcher` و`sendPlatformMessage` و`setMessageHandler` و`channelBuffers` و`ChannelBuffers` و`BackgroundIsolateBinaryMessenger` إلى `guestForbiddenIdentifiers`، مع اختبار لكل منها. والأفضل أيضاً إزالة `dart:ui` من قائمة سماح الضيف، لأن ما يحتاجه الضيف من `Color` و`TextDirection` وغيرهما يصله عبر `package:flutter`. تُغلق قبل بدء FE-06، كما في المراجعة السابقة.

## ملاحظات جديدة

### حرج
لا يوجد.

### مهم

#### ج1. تجاوز قائمة السماح في السجلات عبر `setBindings` على المسجّل الفرعي، ومنه `request.log`
- **الملف:** `backend/src/logger.ts` السطر 175. الكود يرقّع `child` فقط ولا يرقّع `setBindings`.
- **الإثبات:** مسار تجريبي يستدعي `req.log.setBindings({ nickname: 'Sara', phone: '+9647701234567' })` أنتج:
  ```
  {"level":"info",...,"reqId":"…","nickname":"Sara","phone":"+9647701234567","msg":"request_completed"}
  {"level":"info",...,"reqId":"…","nickname":"Sara","phone":"+9647701234567","method":"GET","route":"/v1/sb",…}
  ```
  أي أن القيم تلتصق بكل سطر لاحق في الطلب، ومنه سطر `onResponse` الذي يكتبه الخادم نفسه. السبب أن pino ينفّذ `setBindings` عبر `asChindings`، ولا تمر قيم المسجّل الفرعي على `formatters.bindings` ولا على `formatters.log`. والقيم تمر أيضاً في `log.child({}).setBindings(...)`، ولا تمر في المسجّل الجذر.
- **لماذا ليست حرجة:** لا يوجد اليوم كود يستدعي `setBindings`، ولا يستدعيه Fastify داخلياً (بحثت في `node_modules/fastify/lib`). لكن `request.log.setBindings` نمط شائع في توثيق Fastify، وقائمة السماح وُعد بأنها تحمي من هذا الخطأ تحديداً (ب8).
- **الحل:** ترقيع `setBindings` كما رُقّع `child`، مثلاً `Object.defineProperty(logger, 'setBindings', { value(b) { proto.setBindings.call(this, filterLogFields(b)); }, writable: false, configurable: false })`، ويرثه كل فرع. ومعه اختبار في `logging.test.ts` لـ `request.log.setBindings` يتحقق من سطر `request_completed` أيضاً. **تُغلق قبل الدمج في `main`.**

#### ج2. الفحوص الإلزامية مع مرشّحات `paths` تمنع دمج الطلبات التي لا تمسها
- **الملفات:** `.github/workflows/app.yml` السطران 9-13، و`backend.yml` السطران 7-11، و`dependencies.yml` السطران 9-18، و`docs/security/secrets-policy.md` البند 9 (الفحوص الإلزامية `gitleaks` و`backend-ci` و`app-ci`).
- **السبب:** إن تخطى GitHub الـ workflow بسبب `paths`، يبقى الفحص الإلزامي المرتبط به «Expected / Waiting» إلى الأبد، فلا يُدمج الطلب. والنتيجة:
  - طلب يمس `docs/` أو `content/` فقط، وهو أغلب عمل الفريق، لا يُدمج أبداً.
  - طلب يمس `backend/` فقط لا يُدمج، لأن `app-ci` لا يعمل عليه. والعكس صحيح أيضاً.
  
  عملياً سيُلجأ إلى التجاوز الإداري أو إلغاء الفحوص الإلزامية، وهذا يُضعف البوابة كلها. وهناك أيضاً عدم اتساق: `dependencies.yml` يقول إن `osv-scan` «يجب أن يكون فحصاً إلزامياً»، لكنه غير مذكور في البند 9، وله المشكلة نفسها.
- **الحل:** إزالة `paths` من حدث `pull_request` في الـ workflows الثلاثة، وجعل القرار داخلها. يكون ذلك بمهمة أولى تحسب الملفات المتغيرة بـ `git diff --name-only "$BASE_SHA" "$HEAD_SHA"` دون action طرف ثالث، ثم تُشغَّل الخطوات الثقيلة بشرط، فتنتهي المهمة الإلزامية «ناجحة» عند عدم الحاجة إليها. ويُضاف `osv-scan` إلى البند 9 أو يُحذف وصفه بالإلزامي. **تُغلق قبل تفعيل حماية `main`.**

### تحسين

- **ت1. قيم بعض الحقول المسموحة ما زالت تقبل نصوصاً يمكن أن تكون اسماً** (`backend/src/logger.ts` الأسطر 47-50). جرّبت: `host: 'sara'`، و`route: '/v1/children/sara'`، و`errorType: 'Sara'` (اسم خطأ معدَّل)، و`errorCode: 'A9647701234567'`، فمرت كلها. هذه القيم تأتي من الكود والإعداد لا من الطلب، فالخطر منخفض. **الاقتراح:** أن يكون `route` من مجموعة القوالب المسجّلة فعلاً في `onRoute` بالإضافة إلى `unmatched`، وأن يُرفض أي `errorCode` فيه أكثر من 4 أرقام متتالية.
- **ت2. حارس التوقيع في Gradle مربوط باسم المهمة** (`app/android/app/build.gradle.kts` السطور 26-28). الشرط `taskNames.any { it.contains("Release") }` لا يلتقط `./gradlew assemble` ولا `build` ولا `bundle`، وهي تبني release أيضاً، فيُوقَّع بمفتاح debug دون خطأ. **الاقتراح:** الفحص في `gradle.taskGraph.whenReady { if (allTasks.any { it.name.endsWith("Release") }) … }`، أو عدم تعيين `signingConfig` لـ release عند غياب الملف، فيفشل Gradle نفسه.
- **ت3. CODEOWNERS يحمي `app/tool/ci.sh` وحده، لا منطق الفحص** (`.github/CODEOWNERS` السطر 15). يستطيع طلب دمج أن يُضعف `app/tool/lib/checks/*.dart` أو `app/tool/bin/` أو `app/tool/lib.sh` أو `app/tool/pubspec.*` دون مراجعة مالك الكود، وهذه الملفات هي بوابة ف1 وقائمة المنع. **الاقتراح:** `/app/tool/` كاملاً، إلا `size/` إن أراد frontend-dev ملكيته.
- **ت4. أخطاء وقت الاستيراد تسبق معالجات العملية** (`backend/src/server.ts` السطر 11). في ESM تُقيَّم الوحدات المستوردة قبل `installProcessHandlers`، فخطأ يحدث عند تحميل `app.js` أو `config.js` يطبع المكدّس كاملاً. وهذا يخالف التعليق «Installed first». الخطر منخفض، لأن هذا الخطأ لا يحمل بيانات طلب. **الاقتراح:** نقل التثبيت إلى وحدة دخول صغيرة تثبّت المعالجات أولاً ثم تستورد `server.js` بـ `await import(...)`، أو تصحيح التعليق.
- **ت5. أسماء ملفات طرفية** (`scripts/security/check-forbidden-files.sh`). الاسم `x.jks ` (بمسافة في آخره) يمر. والاسم الذي فيه سطر جديد يُرفض كما يجب، لكنه يُطبع على سطرين لأن الأسماء تُحوَّل إلى أسطر قبل `printf %q`. **الاقتراح:** `\.(jks|…)[[:space:]]*$`، والطباعة مباشرة من الأنبوب المفصول بـ NUL.
- **ت6. `packages/core` يُحلّ دون قفل** (`app/tool/ci.sh` السطر 22). هذه بقية من ت4 في المراجعة السابقة، ومُغلقة جزئياً: سكربتات البناء والأداة صارت تستخدم `--enforce-lockfile`، لكن تحليل core واختباراته يجريان على حل عائم. **الاقتراح:** تحليل core واختباره من سياق `app/` بالقفل الملزم.

## ما تحققت منه ووجدته سليماً في الكود الجديد

- **الـ workflows:**
  - `permissions: contents: read` على المستوى الأعلى، و`issues: write` لمهام الإبلاغ وحدها.
  - `persist-credentials: false` في كل checkout.
  - لا actions من طرف ثالث، والأدوات من أرشيفات رسمية بمجاميع SHA تحققت منها.
  - كل القيم الخارجية تمر عبر `env`، ولا تعبيرات `${{ }}` داخل `run` إلا `runner.temp` في `env` (ت6 السابقة مغلقة).
  - لا أسرار في `app.yml`، والبناء موقّع بمفتاح debug للتحقق فقط.
  - `npm ci --ignore-scripts`.
- **حزمة `app/tool`:**
  - معزولة عن حل التطبيق، و`publish_to: none`، والقفل ملتزم ومفحوص بقائمة المنع.
  - التحليل بـ `parseString`، والرموز تُفحص دون التعليقات مع ما داخل `${…}`.
  - الـ URI غير الثابت، والمخططات غير `package:` و`dart:`، والمسارات المطلقة، والملفات غير الموجودة، والروابط الرمزية: كلها مخالفات لا تخطٍّ.
  - تعليقات XML وKotlin تُزال قبل الفحص (ت1 السابقة).
  - الـ manifest المدمج له قائمة سماح للمكوّنات (ت2 السابقة).
  - `PrivacyInfo.xcprivacy` موجود، وفيه `NSPrivacyTracking=false`، ويُفحص (ت9 السابقة).
  - الاتجاه العمودي فقط على المنصتين (ت8 السابقة، مؤقت حتى يؤكده ux-designer).
  - `HASSALATI_IOS_TEAM_ID` يُتحقق منه، و`make_probe_copy.sh` يرفض الوسائط غير المعروفة ويستثني ملفات التوقيع (ت6 وت7 السابقتان).
  - `assert_outside_repo` يحسب المسار قبل الإنشاء، و`mapping.txt` يُنسخ خارج المستودع (ت5 السابقة).
- **`process-handlers.ts`:** يكتب `errorFields` فقط عبر المسجّل، ثم `flush`، ثم الخروج بالرمز 1 داخل `finally`، فيخرج حتى لو فشل التسجيل. وهو مختبر عبر عملية فرعية.
- **خطّاف رفض الجسم:** يعمل في `onRequest` قبل التحليل، ويشمل المسارات غير الموجودة، ولا يُستدعى المعالج بعد الرد.
- **الإعداد:** `CHANGE_ME` يُكشف دون حساسية لحالة الأحرف أو الفواصل (ت2 السابقة). و`405` و`429` لهما رمزان في `ERROR_CODES` و`openapi.yaml` (ت3 السابقة).
- **الخصوصية ورصيد المحاكاة:** لا جمع بيانات جديد، ولا مفاهيم مالية حقيقية، ولا SDK إعلاني أو تتبعي. والحزمة الجديدة الوحيدة `analyzer` أداة تطوير معتمدة بشروط من tech-lead.
- **الأسرار:** لا أسرار في الفرق. اسم حساب GitHub في `CODEOWNERS` معرّف عام لا سر.

## شروط الانتقال والدمج

- **إلى qa-tester:** لا ملاحظة حرجة مفتوحة، فيمكن الانتقال الآن.
- **قبل الدمج في `main`:**
  - ج1 (backend-dev).
  - ج2 (tech-lead).
  - تفعيل إعدادات GitHub في البند 9 من السياسة (المؤسس).
- **قبل بدء FE-06:** FE-م6 (frontend-dev).
- **قبل إغلاق FE-01:** تقرير الحجم (ش9)، وقفل Gradle وCocoaPods (TL-03 البند 6).
- التحسينات ت1-ت6 غير ملزمة، ويُستحسن إغلاق ت2 وت3 مع ج2.
