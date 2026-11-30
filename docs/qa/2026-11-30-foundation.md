# تقرير اختبار: أساس الدرس الأول (FE-01، BE-01، TL-02، TL-03)

| البند | القيمة |
|---|---|
| المختبر | qa-tester |
| التاريخ | 2026-11-30 |
| الفرع / الالتزام | `foundation/lesson-001` عند `7f29155` (شجرة نظيفة) |
| المراجعة السابقة | `docs/reviews/2026-11-30-foundation-third-review.md` (معتمد مع ملاحظات). المراجعة الأخيرة لـ code-reviewer كانت تجري بالتوازي، فلم أطّلع على نتيجتها |
| المواصفات | `docs/architecture/tasks-lesson-001.md` (FE-01، BE-01، TL-02، TL-03)، و`docs/privacy/reviews/` (ب8، ف4، ف5) |
| **الحالة** | **ناجح مع ملاحظات** |

## الخلاصة

- **عدد الحالات المختبرة:** 138 حالة نفّذتها بنفسي، فنجح منها 137 وفشلت حالة واحدة (Q1). ويُضاف إليها تشغيل الحِزم الآلية الموجودة، وكلها ناجحة: 70 اختباراً للخادم، و3 للتطبيق، و81 لـ `app/tool`، و273 و17 و16 في سكربتات الأمان.
- **الأخطاء:** واحد بخطورة متوسطة (Q1)، واثنان بخطورة منخفضة (Q2 وQ3). لا يوجد خطأ حرج ولا عالٍ.
- **Q1 يجب أن يُعالج قبل الدمج إلى `main`،** إما بإصلاحه وإما بتأجيل مكتوب من tech-lead في `docs/security/dependencies.md` القسم 6. فهو معيار قبول صريح في TL-03 لم يتحقق. وما عداه من معايير FE-01 وBE-01 وTL-02 وTL-03 القابلة للاختبار في هذه البيئة تحقق.
- **ملاحظات المراجعة الثالثة التي تحققت منها بالتشغيل:**
  - **FE-م6 مغلقة:** صار إثبات التجاوز بـ `createBinaryMessenger` يُكشف (الحالة A3).
  - **ج4 مغلقة:** شغّلت `osv-scanner` 2.7.1 على ملفات القفل الخمسة، فلم يجد أي ثغرة.
  - **ت10 مغلقة:** صار رمز الخطأ `ERR_SARA` يُسجَّل `OTHER` (الحالة H10).

## البيئة

| العنصر | القيمة |
|---|---|
| النظام | Linux x86_64 (حاوية)، 4 أنوية، 15GB ذاكرة |
| Node.js | 22.23.5 |
| Flutter | 3.50.1 (مطابق لـ `.flutter-version`) |
| Android SDK | `/home/user/tools/android-sdk` (build-tools 36.0.0)، وbundletool 1.18.3، وJava 17 |
| gitleaks | 8.30.1 (الإصدار المطلوب في الخطاف وCI) |
| osv-scanner | 2.7.1، نزّلته إلى الـ scratchpad وتحققت من SHA-256 المثبت في `dependencies.yml` |

**طريقة العمل:** نفّذت كل التجارب في نسخ مستنسخة داخل الـ scratchpad: `repo` لـ CI والحجم، و`repo2` للفحوص السلبية واختبارات widget الإضافية، و`hooktest` للخطاف، و`be/run` لتشغيل الخادم. لم أعدّل أي ملف في المستودع غير هذا التقرير، ولم أضف شيئاً إلى `tests/`، لأن الاختبارات المؤقتة لا تحتاج أن تبقى. وشغّلت مرة واحدة `npm run build` و`npm test` داخل `backend/` في المستودع. هذان يعيدان كتابة `dist/`، وهو مجلد متجاهَل، وقد تزامن ذلك مع عمل code-reviewer، فاختفى `dist/src/main.js` لحظياً. لذلك نقلت تشغيل الخادم بعدها إلى نسخة مبنية في الـ scratchpad.

---

## 1. الخادم (BE-01)

شغّلت الخادم فعلياً عبر `node dist/src/main.js`، بـ `APP_ENV=test` وبقيمة `DATABASE_URL` المأخوذة من `test/helpers.ts`، أي الوسم `test_only_not_a_secret`. ثم اختبرته بـ curl.

وفي كل طلب حقنت بيانات حساسة وهمية في المسار أو الاستعلام أو الجسم أو الترويسات: هاتف `+9647701234567`، وبريد `sara@example.com`، وOTP `482913`، واسم مستعار `سارة`/`sara`، وترويسة `Authorization: Bearer …`.

### 1.1 المسارات والطلبات (خادم الإنتاج نفسه)

| # | الحالة | النتيجة | سطر السجل |
|---|---|---|---|
| C1 | `GET /v1/health` | 200 `{"status":"ok"}`، و`cache-control: no-store`، و`nosniff` | `route:"/v1/health"`، `statusCode:200` |
| C2 | `HEAD /v1/health` | 200 دون جسم | `method:"HEAD"` |
| C3 | مسار غير معروف مع هاتف وبريد وOTP في المسار والاستعلام | 404 `not_found` | `route:"unmatched"`، ولا يظهر المسار الخام |
| C4 | `/admin` | 404 | `unmatched` |
| C5 | `/v1/health?nickname=…&phone=…` | 400 `validation_failed` | لا يظهر الاستعلام |
| C6 | POST بجسم 20KB، أكبر من الحد 16KiB | 413 `payload_too_large` | `statusCode:413` |
| C7 | جسم كبير إلى مسار غير معروف | 413 | - |
| C8 | `text/plain` إلى `/v1/health` (لا مسار POST) | 404 | - |
| C9 | `x-www-form-urlencoded` إلى `/v1/health` | 404 | - |
| C10 | GET بجسم JSON فيه اسم مستعار وOTP | 400 `bad_request` | - |
| C11 | DELETE بجسم JSON فيه بريد | 400 `bad_request` | - |
| C12 | DELETE دون جسم | 404 | - |
| C13 | GET بجسم `text/plain` | 400 | - |
| C14 | JSON مكسور | 400 `bad_request` | - |
| C15 | ترويسات فيها هاتف وBearer وUser-Agent | 200 | لا تظهر أي ترويسة |
| C16 | `OPTIONS` | 404 | - |
| C17 | GET بجسم `Transfer-Encoding: chunked` | 400 `bad_request` | - |
| T1 | طلب بطيء: ترويسات ثم جسم ناقص | أُغلق الاتصال بعد 10,009ms، وهي المهلة المضبوطة | لا سطر سجل (انظر الملاحظة م1) |

### 1.2 Content-Type والتحقق بالمخطط (مسار POST للاختبار)

لا يحتوي العقد الحالي مسار POST، فلا يمكن اختبار رد 415 على مسارات الإنتاج. لذلك بنيت تطبيق الإنتاج نفسه (`buildApp`) في الـ scratchpad، وسجّلت فيه عبر الخيار `registerExtraRoutes` مساراً للاختبار هو `POST /v1/qa/strict` بمخطط مغلق، ومساراً يرمي خطأً فيه بيانات حساسة. ثم شغّلته على منفذ حقيقي واختبرته بـ curl.

| # | الحالة | النتيجة |
|---|---|---|
| H1 | JSON صالح | 200 |
| H2 | `text/plain` | 415 `unsupported_media_type` |
| H3 | `x-www-form-urlencoded` | 415 |
| H4 | `application/xml` | 415 |
| H5 | دون Content-Type | 415 |
| H6 | `application/json; charset=utf-8` | 200 |
| H7 | حقل غير معروف (`nickname`، `phone`) | 400 `validation_failed`، ولا يُحذف الحقل بصمت |
| H8 | جسم كبير | 413 |
| H9 | `__proto__` | 400 `bad_request` |
| H10 | استثناء رسالته فيها هاتف وبريد وOTP واسم، ورمزه `ERR_SARA` | 500 `internal_error`، والسجل `errorType:"Error"` و`errorCode:"OTHER"` فقط |
| H11 | نوع خاطئ (`"482913"` بدل رقم) | 400، دون تحويل للنوع |
| H12 | `application/vnd.api+json` | 415 |

### 1.3 رفض الإقلاع (لا قيم افتراضية للأسرار)

| # | الحالة | رمز الخروج | الرسالة (stderr) |
|---|---|---|---|
| S1 | `DATABASE_URL` غير موجود | 1 | `missing or placeholder: DATABASE_URL` |
| S2 | فارغ | 1 | نفسها |
| S3 | قيمة `.env.example` (`CHANGE_ME`) | 1 | نفسها |
| S4 | قيمة اختبار (`test_only_not_a_secret`) مع `APP_ENV=production` | 1 | `invalid: DATABASE_URL` |
| S5 | `APP_ENV` غير موجود | 1 | `missing or placeholder: APP_ENV` |
| S6 | `mysql://admin:SuperSecretP4ss@…` | 1 | `invalid: DATABASE_URL`، **دون طباعة القيمة** |
| S7 | مسافات فقط | 1 | missing |
| S8 | `change-me` بأحرف صغيرة | 1 | missing |
| S9 | `.env.example` كما هو | 1 | missing |
| S10 | `PORT=99999` | 1 | `invalid: PORT` |
| S11 | إنتاج بقيمة تشبه الحقيقية | يعمل | `server_started`، `appEnv:"production"` |
| S12 | المنفذ مشغول | 1 | `startup_failed: Error EADDRINUSE` |

### 1.4 فحص السجلات (ب8)

جمعت كل ما أخرجه الخادم في كل الحالات أعلاه، وهو 44 سطراً. **لم يظهر فيها شيء** من الهاتف، أو البريد، أو OTP، أو الاسم المستعار بالعربية أو اللاتينية، أو كلمات المرور، أو قيمة الاختبار، أو Bearer، أو أي استعلام (`?`).

المفاتيح التي ظهرت في السجلات هي هذه فقط: `level`، و`time`، و`msg`، و`appEnv`، و`reqId`، و`method`، و`route`، و`statusCode`، و`responseTimeMs`، و`ip`، و`errorType`، و`errorCode`. وعنوان IP مسموح في `data-inventory.md` السطر 58.

وشغّلت أيضاً `npm test`، فنجحت الاختبارات الـ 70. و`npm audit --audit-level=high` أعطى 0 ثغرات.

---

## 2. التطبيق (FE-01)

### 2.1 CI الكامل

شغّلت في نسخة نظيفة الأمر `ANDROID_HOME=/home/user/tools/android-sdk bash tool/ci.sh --android`، مع Flutter 3.50.1 في PATH، فانتهى بـ **`CI: OK`** ورمز الخروج 0. وشمل التشغيل ما يلي:

- `pub get --enforce-lockfile` للحزم الثلاث.
- مطابقة الترجمة المولّدة.
- التنسيق.
- الفحوص المعمارية: `OK: لا مخالفات معمارية`.
- `flutter analyze` ثلاث مرات: `No issues found`.
- الاختبارات: 3 للتطبيق، و81 لـ `tool`.
- بناء AAB الإصدار في 112.9s، بحجم 45.1MB.
- فحص الـ manifest المدمج: `OK: release (org.smartmoney.hassalati)`.

### 2.2 الـ manifest المدمج والـ AAB (فحص يدوي)

فحصت ثلاثة مصادر:

- الـ manifest المدمج في `processReleaseManifest`.
- `bundletool dump manifest` على الـ AAB.
- APK شامل ولّدته بـ `bundletool build-apks --mode=universal` وفحصته بـ `aapt2` و`dexdump`.

| # | المعيار | النتيجة |
|---|---|---|
| M1 | الأذونات | `INTERNET` و`ACCESS_NETWORK_STATE` فقط، ومعهما الإذن الداخلي `org.smartmoney.hassalati.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` بمستوى `signature`. وهذه هي الصيغة الضيقة المعتمدة لـ ف4. **ناجح** |
| M2 | AD_ID | غائب من الـ manifest المدمج ومن الـ AAB، والمصدر فيه `tools:node="remove"`. **ناجح** |
| M3 | `allowBackup="false"` و`fullBackupContent="false"` | موجودان في الـ AAB. **ناجح** |
| M4 | `dataExtractionRules` | القواعد المترجمة في الـ APK تستثني النطاقات التسعة كلها (من root إلى device_sharedpref)، في `cloud-backup` وفي `device-transfer`. **ناجح** |
| M5 | `minSdkVersion 26` | `minSdkVersion="26"`، و`targetSdkVersion="36"`. **ناجح** |
| M6 | `enableOnBackInvokedCallback="true"` | موجود. **ناجح** |
| M7 | `shouldRestoreAndSaveState` | المصدر يعيد `false`. **وفي dex الإصدار لا توجد الدالة باسمها**، لأن R8 نشر القيمة الثابتة `false` إلى مواضع الاستدعاء وحذف الدالة. تحققت من السلوك نفسه: لا يوجد `putByteArray` في الـ dex أصلاً، فلا تُحفظ بيانات استعادة. ومسار الاستعادة يقرأ `"framework"` ثم يهمل القيمة، ولا يستدعي `setRestorationData`. **ناجح** (انظر الملاحظة م2) |
| M8 | R8 والتعتيم والرموز خارج المستودع | `libapp.so` للمعماريات الثلاث بلا أي قسم `.debug`، ولا تظهر فيه أسماء أصناف Dart مثل `HassalatiApp`. أصناف Java معتمة (`FlutterActivity → l6`). والرموز وملف R8 في `/root/.hassalati/symbols/0.1.0+1/android/` خارج المستودع. **ناجح** (انظر Q3) |
| M9 | لا إعلانات ولا تتبع | لا `gms` ولا `firebase` ولا `analytics` ولا `ads` ولا `billing` في الـ dex ولا في `gradle.lockfile`. **ناجح** |
| M10 | `IPHONEOS_DEPLOYMENT_TARGET 15.0` | ثابت في الإعدادات الثلاثة في `project.pbxproj`. هذا فحص للملف فقط، **دون بناء iOS** |
| SG1 | حارس التوقيع: `./gradlew -m :app:bundleRelease` دون متغيرات | يُرفض برسالة `Release build refused: HASSALATI_SIGNING_PROPERTIES is not set`. **ناجح** |
| SG2 | مع `HASSALATI_ALLOW_DEBUG_SIGNING=1` | يمر. **ناجح** |

### 2.3 الفحوص الآلية: تجارب سلبية (تُدخل مخالفة وتتوقع الرفض)

نفّذت كل تجربة في `repo2` على حدة، ثم أعدت الملفات إلى حالتها.

| # | المخالفة المُدخلة | النتيجة |
|---|---|---|
| A1 | الضيف يستورد `package:core/storage/storage.dart` | رُفض (`guest-boundary`) |
| A2 | الضيف يستخدم `dart:io` و`HttpClient()` | رُفض (`guest-types`) |
| A3 | إثبات FE-م6: `ServicesBinding.instance.createBinaryMessenger()` مع `// ignore:` | رُفض بمخالفتين: النوع `ServicesBinding` والنوع `BinaryMessenger`. **FE-م6 مغلقة** |
| A4 | الضيف يستورد ملفاً خارجه يصدّر `core/sync` | رُفض، وتُطبع السلسلة كاملة |
| A5 | الضيف يستورد `core/api` بمسار نسبي | رُفض |
| A6 | `restorationScopeId` في `app.dart` | رُفض |
| A7 | حذف سطر إزالة AD_ID | رُفض |
| A8 | `allowBackup="true"` | رُفض |
| A9 | حذف `shouldRestoreAndSaveState` | رُفض |
| A10 | `minSdk = 24` | رُفض |
| A11 | `IPHONEOS_DEPLOYMENT_TARGET = 13.0` | رُفض |
| A12 | إذن `CAMERA` في manifest المصدر | رُفض |
| A13 | `enableOnBackInvokedCallback="false"` | رُفض |
| A14 | `firebase_analytics` في `pubspec.lock` | رُفض (`banned-package`) |
| A15 | `sentry_flutter` | رُفض |
| A16 | `google_mobile_ads` | رُفض |
| A17 | `in_app_purchase` | رُفض |
| A18 | `play-services-ads` في `gradle.lockfile` | رُفض |

### 2.4 RTL والعربية واختبارات widget إضافية

راجعت `app/test/app_test.dart`، وفيه 3 اختبارات تتحقق من: اللغة `ar`، و`TextDirection.rtl`، والعنوان معرّف كترويسة لقارئ الشاشة، واحترام تكبير الخط ×2.

وكتبت 26 اختبار widget إضافياً، وشغّلتها في `repo2` دون أن أضيفها إلى المستودع، **فنجحت كلها**:

| المجموعة | العدد | ما تتحقق منه |
|---|---|---|
| لغة الجهاز غير عربية | 4 | لغة الجهاز `en_US` أو `ku` أو `fr_FR` أو `ar_IQ`: يبقى التطبيق بالعربية وRTL، وعنوان النافذة `حصّالتي` |
| أحجام الشاشات وتكبير الخط | 20 | 5 أحجام (320×480، و360×640، و412×915، و800×1280، و1366×1024 أفقي) × 4 مستويات تكبير (1.0، و1.3، و2.0، و3.0). النتيجة: لا استثناء overflow، و`didExceedMaxLines == false`، واتجاه الفقرة RTL، ومستطيل العنوان داخل الشاشة، أي أن النص لا يُقص |
| الدلالات | 1 | العقدة الدلالية للعنوان بـ `textDirection: rtl` والتسمية الصحيحة |
| خيارات الوصول | 1 | التباين العالي وتقليل الحركة والخط العريض لا تكسر الشاشة |

**حدود هذا الاختبار:** اختبارات widget تستخدم خط الاختبار، لا الخط العربي الحقيقي. فهي لا تثبت تشكيل الحروف العربية، ولا عدم قص الحروف ذات الامتدادات الرأسية بالخط الفعلي. وهذا يحتاج جهازاً أو محاكياً، ويُختبر مع FE-02 حين تُضاف الخطوط.

### 2.5 الحجم (ش9)

شغّلت `tool/size/measure_android_size.sh` مرتين في النسخة النظيفة. الرقم المعتمد في كل الصفوف هو حجم التنزيل لـ arm64-v8a.

| القياس | التقرير `lesson-001-android.md` | قياسي | الفرق |
|---|---|---|---|
| الهيكل الفارغ | 7,234,611 | **7,234,664** | +53 بايت |
| مع أصول العيّنة (4.5MB) | 11,746,703 | **11,746,764** | +61 بايت |
| الهيكل الفارغ: حجم AAB | 45,113,319 | 45,113,415 | +96 |
| مع العيّنة: حجم AAB | 49,648,207 | 49,648,315 | +108 |
| الهيكل الفارغ: armeabi-v7a | 6,729,845 | 6,729,845 | 0 |
| الهيكل الفارغ: x86_64 (MIN) | 7,446,660 | 7,446,659 | -1 |

**الأرقام مطابقة.** الفروق أقل من 110 بايت، وسببها على الأرجح التزام `7f29155` اللاحق للقياس، أو اختلاف مسار البناء. والهامش حتى 15MB مع العيّنة هو 3,253,236 بايت، **فحكم ش9 لـ Android صحيح**.

---

## 3. الأمان (TL-02، TL-03)

### 3.1 الخطاف `pre-commit`

جهّزت نسخة مؤقتة خارج المستودع، وفعّلت فيها `git config core.hooksPath .githooks`، مع gitleaks 8.30.1 في PATH. والأسرار المستخدمة **وهمية، وتُولَّد عشوائياً عند التشغيل**.

| # | المحاولة | المتوقع | الفعلي |
|---|---|---|---|
| F1-F10 | `upload.jks`، و`release.keystore`، و`key.properties`، و`google-services.json`، و`GoogleService-Info.plist`، و`backend/.env`، و`k.jks.bak`، و`DIST.P12` (أحرف كبيرة)، و`a.mobileprovision`، و`server.pem` | رفض | **رُفضت كلها** |
| F11 | `backend/sub/.env.example` | قبول | قُبل |
| F12 | `app/مفتاح.jks` (اسم عربي) | رفض | رُفض |
| F13 | `docs/notes.jks.md` | قبول | قُبل |
| S1 | `DATABASE_URL=postgres://admin:<عشوائي>@…` في `.ts` | رفض | رُفض، والقيمة **محجوبة** في المخرجات (`--redact`) |
| S2 | مفتاح AWS (`AKIA…` مع سر) | رفض | رُفض |
| S3 | رمز GitHub (`ghp_…`) | رفض | رُفض، ولم يُطبع |
| S4 | مفتاح RSA خاص (PEM) | رفض | رُفض |
| S5 | `storePassword = "…"` في Gradle | رفض | رُفض |
| S6 | `SMS_API_KEY` في Dart | رفض | رُفض |
| S7 | `DATABASE_PASSWORD=…` داخل ملف Markdown عربي | رفض | رُفض |
| S8 | رابط بعناصر `CHANGE_ME` النائبة في `docs/setup-sample.md` | قبول | قُبل |
| S9 | قيمة `test_only_not_a_secret` | قبول | قُبل |
| S10 | ملف نظيف | قبول | قُبل |
| S11 | Slack webhook | رفض | رُفض |
| S12 | `sk_live_…` (Stripe) | رفض | رُفض |
| G1 | gitleaks غير مثبّت | رفض الالتزام | رُفض: `gitleaks is not installed. Install 8.30.1` |
| G2 | gitleaks بإصدار آخر (8.18.0) | رفض الالتزام | رُفض: `8.18.0 found, 8.30.1 required` |

في التشغيل الأول سمّيت ملف S8 بـ `.env.sample.txt`، فرُفض بالاسم. وهذا صحيح، لأن النمط `.env.*` ممنوع عمداً، فالخطأ كان في تصميم حالتي. ثم أعدت الحالة باسم ملف عادي فقُبلت.

### 3.2 محاكاة CI عند تجاوز الخطاف بـ `--no-verify`

| # | الحالة | النتيجة |
|---|---|---|
| B1 | التزام بـ `--no-verify` فيه سر وملف `.jks`، ثم `gitleaks git --log-opts=base..HEAD` بإعداد المستودع كما في `secrets-scan.yml` | `leaks found: 1`، ورمز الخروج 1 |
| B2 | `check-forbidden-files.sh --tracked` على النسخة نفسها | رُفض `upload.jks`، ورمز الخروج 1 |
| B3 | `gitleaks git` على تاريخ الفرع الحقيقي كاملاً (34 التزاماً) | `no leaks found` |
| B4 | `check-forbidden-files.sh --history` و`--tracked` على الفرع الحقيقي | OK |
| B5 | `gitleaks dir` على شجرة العمل بعد البناء | 16 نتيجة، **كلها داخل ملفات `build/test_cache/*.dill` المتجاهَلة**، ولا شيء في ملف متتبَّع |
| B6 | سكربتات الانحدار | `test-check-forbidden-files`: 273/0، و`test-gitleaks-config`: 17/0، و`test-changed-paths`: 16/0. ويغطي الأخير حالة إعادة التسمية التي أشارت إليها ج3 |

### 3.3 التبعيات

| # | الحالة | النتيجة |
|---|---|---|
| D1 | `osv-scanner scan source` على ملفات القفل الملتزمة الخمسة، بالأمر نفسه الذي في `dependencies.yml` | `No issues found`، ورمز الخروج 0. وعدد الحزم: gradle 58، وcore 31، وapp 41، وtool 38، وnpm 146. **ج4 مغلقة** |
| D2 | `npm audit --audit-level=high` | 0 ثغرات |
| D3 | حزمة npm ممنوعة (`@sentry/node`) في `backend/package-lock.json` | **فشل**، انظر Q1 |
| A14-A18 | حزم pub وmaven ممنوعة | رُفضت (القسم 2.3) |

---

## 4. الأخطاء

### Q1. لا يوجد فحص لقائمة المنع على `backend/package-lock.json` (TL-03)
- **الخطورة:** متوسطة. معيار قبول في TL-03 لم يتحقق. ولا يوجد اليوم أي تطابق، فالحزم الحالية نظيفة.
- **المعيار:** «فحص CI يُفشل البناء عند أي حزمة من قائمة المنع في `pubspec.lock` أو Gradle أو CocoaPods أو `package-lock.json`».
- **الخطوات:**
  1. في نسخة مؤقتة، أضف إلى `backend/package-lock.json` مدخلاً `node_modules/@sentry/node`، وأضفه إلى `dependencies` في الجذر. هذا الاسم ممنوع في `docs/security/package-denylist.txt` السطر 185 (`npm @sentry/.*`).
  2. شغّل `dart run bin/check_architecture.dart <app>`، وهو الفحص الوحيد الذي يقرأ قائمة المنع.
  3. راجع خطوات `.github/workflows/backend.yml`.
- **المتوقع:** يفشل فحص ما في CI ويذكر الحزمة وسطر القائمة.
- **الفعلي:** `OK: لا مخالفات معمارية`. فحص `app/tool` لا يقرأ إلا `pubspec.lock` و`gradle.lockfile` و`Podfile.lock`. و`backend.yml` يشغّل `npm ci` و`npm audit` واللنت والاختبارات فقط. ولا يذكر أي ملف خارج `app/` اسم `package-denylist`. فالأنماط الأحد عشر من نوع `npm` في القائمة لا يطبّقها أي فحص.
- **ملاحظة:** هذا البند غير مذكور كبند مفتوح في `dependencies.md` القسم 6. فقد يُفهم خطأً أنه منفّذ.
- **الجهاز / الفئة العمرية:** لا ينطبق (CI).
- **الاقتراح (القرار لـ tech-lead وbackend-dev):** خطوة في `backend.yml` تقرأ أسماء الحزم من `package-lock.json`، أي مفاتيح `packages` بعد `node_modules/`، وتطابقها كاملة دون حساسية لحالة الأحرف مع أنماط `npm`. ويُضاف لها اختبار انحدار. أو يُسجَّل تأجيل مكتوب بمالك وموعد في `dependencies.md` القسم 6.

### Q2. بنود قديمة في `docs/security/dependencies.md` القسم 6
- **الخطورة:** منخفضة (توثيق).
- **الخطوات:** اقرأ جدول «ما بقي من TL-03 (مفتوح)»، ثم قارنه بما يحدث عند التشغيل.
- **المتوقع:** الجدول يطابق الحالة الفعلية.
- **الفعلي:**
  1. «فحص قائمة المنع في تبعيات Gradle» مكتوب **مفتوح**، لكنه منفّذ ويعمل (الحالة A18).
  2. سطر osv-scanner يقول «لم يُشغّل محلياً»، وقد شغّلته في هذا الاختبار فنجح (D1).
  3. السطر نفسه يقول إن `app/packages/core/pubspec.lock` «غير ملتزم»، وهو ملتزم ويفحصه osv.
- **الجهاز / الفئة العمرية:** لا ينطبق.

### Q3. مجلد الرموز وملف R8 يُعاد استخدامهما لكل بناء بالإصدار نفسه
- **الخطورة:** منخفضة.
- **الخطوات:** ابنِ الإصدار مرتين من التزامين مختلفين، أو في نسختين بالتوازي، والإصدار `0.1.0+1` لم يتغير. وهذا ما حدث فعلاً اليوم: بنائي وبناء code-reviewer كتبا في المكان نفسه.
- **المتوقع:** رموز كل بناء موزَّع تبقى قابلة للاسترجاع، وتطابق الـ AAB الذي يخصها.
- **الفعلي:** `/root/.hassalati/symbols/0.1.0+1/android/` (`r8-mapping.txt` و`app.android-*.symbols`) يُستبدل بصمت. فإن أُعيد بناء نسخة بالرقم نفسه بعد رفعها، تضيع الرموز الصحيحة لفك تتبعات الأعطال. وفي CI لا خطر، لأن كل مشغّل جديد.
- **الاقتراح:** إضافة SHA الالتزام أو `pg_map_hash` إلى اسم المجلد، أو رفض الكتابة فوق مجلد موجود في بناء الإصدار الموقّع.
- **الجهاز / الفئة العمرية:** لا ينطبق.

## 5. ملاحظات (ليست أخطاء)

- **م1.** الطلب الذي يتجاوز المهلة يُغلق بعد 10s دون رد 408 ودون سطر سجل. السلوك آمن، لكن محاولات slowloris لن تظهر في السجلات. للنظر فيه مع BE-13 (المراقبة).
- **م2.** دالة `shouldRestoreAndSaveState` لا توجد باسمها في dex الإصدار، بسبب تحسين R8 (الحالة M7). أي فحص مستقبلي على الـ dex يجب أن يتحقق من السلوك، أي غياب `putByteArray("framework")`، لا من اسم الدالة.
- **م3.** يطبع البناء التحذير `The generated ELF library contains unobfuscated DWARF debugging information` لكل معمارية. تحققت أن `libapp.so` الموزَّعة بلا أقسام `.debug`، فالتحذير يخص الملف الوسيط قبل التقسيم.
- **م4.** طلب POST على مسار GET فقط يعيد 404 لا 405. هذا موثّق في الاختبار `does not accept other methods` ومقبول، لكن الرمز `method_not_allowed` في العقد لا يصدر حالياً.
- **م5.** وصف FE-01 يذكر «اعتماد `parent-dashboard/` كحزمة مسار». هذا مؤجّل بتعليق في `pubspec.yaml` إلى PD-01، و`parent-dashboard/` فارغ، فلم أختبره.
- **م6.** ظهرت أثناء البناء الرسالة `Caught exception: Already watching path: /home/user/smartmoney0/app/android`، وسببها خدمة Gradle المشتركة بين بنائي وبناء code-reviewer. لم تؤثر في النتيجة.

## 6. البنود العامة في دور qa-tester وانطباقها هنا

| البند | الحالة في هذا النطاق |
|---|---|
| الفئتان 6-8 و9-12 | **لا ينطبق بعد.** لا شاشة ولا محتوى خاص بفئة، والموجود تعداد `AgeGroup` فقط. السرد الصوتي وحجم النص للفئة الأصغر يُختبران مع FE-04 وFE-07 وFE-09 |
| رصيد المحاكاة | **لا ينطبق بعد.** لا حقل رصيد ولا مسار له في الكود أو العقد. والعقد ينص على أنه لا دفع ولا شحن ولا سحب ولا تحويل، وقائمة المنع ترفض حزم الشراء والإعلانات (A16 وA17 وM9) |
| الخصوصية: الموافقة والسحب والحذف والتصدير ولوحة الوالدين | **لا ينطبق بعد** (BE-02 وBE-05 وBE-08 وBE-11 وPD-*). ما يخص الأساس هنا هو ب8 وف4 وف5، وقد نجح |
| دون إنترنت والمزامنة | **لا ينطبق بعد** (FE-12 وBE-07) |
| الأجهزة وإمكانية الوصول | القسم 7 |
| اللغة وRTL وعدم القص | ناجح في اختبارات widget (القسم 2.4)، مع حدود الخط المذكورة هناك |

## 7. ما لم يُختبر، وسببه

| البند | السبب |
|---|---|
| **iOS** كله: البناء، وتقرير App Thinning، و`PrivacyInfo.xcprivacy`، واستثناء iCloud Backup (ف5)، وVoiceOver | لا يوجد macOS في البيئة. والموجود هو فحص ثابت لـ `IPHONEOS_DEPLOYMENT_TARGET` فقط (M10 وA11). وقياس ش9 لـ iOS ما زال معلّقاً حسب `lesson-001-android.md` |
| **تشغيل CI على GitHub Actions**: `app.yml`، و`backend.yml`، و`secrets-scan.yml`، و`dependencies.yml`، و`ios-build.yml`، وحماية الفرع، والفحوص الإلزامية، وCODEOWNERS، والفحص الأسبوعي | لا وصول إلى GitHub Actions من هنا. ما فعلته هو تشغيل الأوامر نفسها محلياً (القسمان 3.2 و3.3، و`ci.sh`) |
| **تشغيل التطبيق على محاكي Android** | لا يوجد `/dev/kvm` في الحاوية، ولا حزمة `emulator` ولا `system-images` في الـ SDK. والمحاكاة دون KVM غير عملية |
| أجهزة Android حقيقية (ضعيفة ومتوسطة)، والأداء، وزمن الإقلاع | لا أجهزة متاحة |
| TalkBack، ومحاكاة عمى الألوان، وأحجام أهداف اللمس على الجهاز | تحتاج جهازاً. والشاشة الحالية نص واحد بلا عناصر تفاعلية، فلا أهداف لمس لقياسها |
| عرض الخط العربي الحقيقي (تشكيل الحروف، والقص الرأسي) | اختبارات widget تستخدم خط الاختبار، والخطوط لم تُضف بعد (FE-02) |
| بناء الإصدار الموقّع الحقيقي | مفاتيح التوقيع خارج المستودع، كما هو مقصود (TL-02) |

## 8. المخرجات (في الـ scratchpad، غير ملتزمة)

- سجل CI: `/tmp/claude-0/-home-user-smartmoney0/8eaa03ca-f9f3-5cf4-ab78-474300e7cb0e/scratchpad/qa-ci.log`
- سجلات الخادم: `/tmp/claude-0/-home-user-smartmoney0/8eaa03ca-f9f3-5cf4-ab78-474300e7cb0e/scratchpad/be/all.log`
- سكربت الخطاف: `/tmp/claude-0/-home-user-smartmoney0/8eaa03ca-f9f3-5cf4-ab78-474300e7cb0e/scratchpad/hooktest.sh`
- اختبارات widget الإضافية: `/tmp/claude-0/-home-user-smartmoney0/8eaa03ca-f9f3-5cf4-ab78-474300e7cb0e/scratchpad/repo2/app/test/qa_rtl_layout_test.dart`
- تقارير الحجم: `/tmp/claude-0/-home-user-smartmoney0/8eaa03ca-f9f3-5cf4-ab78-474300e7cb0e/scratchpad/size-empty.txt` و`size-sample.txt` في المجلد نفسه
- manifest الـ AAB وdump الـ dex: `/tmp/claude-0/-home-user-smartmoney0/8eaa03ca-f9f3-5cf4-ab78-474300e7cb0e/scratchpad/aab/`
