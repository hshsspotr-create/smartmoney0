# المراجعة الأخيرة قبل الدمج في `main`: الأساس (BE-01، TL-02/03، FE-01)

| البند | القيمة |
|---|---|
| المراجع | code-reviewer |
| التاريخ | 2026-11-30 |
| الفرع | `foundation/lesson-001` عند `7f29155` |
| النطاق | (1) إغلاق ملاحظات `docs/reviews/2026-11-30-foundation-third-review.md` في `bbf9b0a..7f29155`: الالتزامات `0752ce1` و`72c5b2a` و`7f29155`. (2) ما لم يُراجَع بعد من `98289cf`: `.github/workflows/ios-build.yml` و`docs/architecture/size/`. هذه مراجعة إغلاق محدودة، لا مراجعة شاملة |
| التقرير السابق | `docs/reviews/2026-11-30-foundation-third-review.md` (معتمد مع ملاحظات) |
| **الحالة** | **معتمد مع ملاحظات**. لا ملاحظة حرجة ولا مهمة مفتوحة. أُغلقت كل ملاحظات المراجعة الثالثة: FE-م6 وج3 وج4 وت7 إلى ت11. والملاحظات الجديدة كلها تحسينات للمتابعة بعد الدمج |

## ما شُغّل

| الفحص | النتيجة |
|---|---|
| `npm test` (backend) | 70 اختباراً، وكلها ناجحة |
| `npm run lint` و`npm run typecheck` | نظيفان |
| `ANDROID_HOME=… bash tool/ci.sh --android` (Flutter 3.50.1) | `CI: OK`. الفحوص المعمارية نظيفة، و`flutter analyze` نظيف في app وcore وtool، و3 اختبارات للتطبيق و81 لـ tool. بُني AAB الإصدار بتوقيع debug، ونجح فحص الـ manifest المدمج: `OK: release (org.smartmoney.hassalati)`. والرموز كُتبت خارج المستودع |
| `test-check-forbidden-files.sh` | 273 ناجحاً، 0 فاشل |
| `test-changed-paths.sh` | 16 ناجحاً، 0 فاشل |
| `test-gitleaks-config.sh` (gitleaks من `scratchpad/gl2`) | 17 ناجحاً، 0 فاشل |
| `check-forbidden-files.sh` | OK |
| `gitleaks git` على التاريخ (34 التزاماً) | لا تسريبات |
| `gitleaks dir` على شجرة العمل | 64 نتيجة، كلها في ملفات kernel مترجمة (`*.dill`) تحت `app/.dart_tool/` و`app/build/` و`app/tool/build/`. هذه ملفات متجاهلة وغير متتبَّعة، ولا نتيجة في أي ملف متتبَّع |
| **osv-scanner 2.7.1** على ملفات القفل الخمسة (الأمر المطلوب) | **`No issues found`، ورمز الخروج 0**. فُحصت 41 حزمة و31 و38 و58 و146 |
| osv-scanner على `gradle.lockfile` القديم (`bbf9b0a`)، نسخة في الـ scratchpad | **رمز الخروج 1**، وعشرات الثغرات في netty وhttpclient وbouncycastle وcommons-lang3. هذا يثبت أن الأداة تصل فعلاً إلى api.osv.dev، وأن ج4 كان سيُفشل `osv-scan` لو لم يُصلح |
| حارس التوقيع: `./gradlew --offline -m` دون متغيرات التوقيع | رُفضت `assemble` و`build` و`bundle` و`:app:assembleRelease` و`:app:bundleRelease` و`:app:packageRelease`، ومعها `packageReleaseUniversalApk` و`signReleaseBundle`. ومرّت `lintRelease` و`:app:compileReleaseKotlin` و`assembleDebug`. أما `installRelease` و`testReleaseUnitTest` فغير موجودتين في المشروع |

شجرة العمل نظيفة بعد التشغيل، وكل التجارب في الـ scratchpad خارج المستودع.

## حالة ملاحظات المراجعة الثالثة

| # | الملاحظة | الحالة | الدليل |
|---|---|---|---|
| FE-م6 | تجاوز حدود الضيف عبر `ServicesBinding.instance.createBinaryMessenger()` مع `// ignore:` | **مغلقة** | التفصيل تحت الجدول |
| ج3 | `changed-paths.sh` لا يرى المسار القديم عند إعادة التسمية | **مغلقة** | `git -c diff.renames=false diff --no-renames` في السطر 33. أعدت `cp3` (نقل `app/tool/guard.dart` إلى `docs/guard.dart`) فصار `relevant=true` في `pull_request` و`push` معاً. وبقيت النتيجة `true` حتى مع `diff.renames=copies` في إعداد المستودع. وأُضيفت 4 حالات إلى `test-changed-paths.sh`: النقل إلى الخارج في الحدثين، والنقل داخل `docs/` فقط (`false`)، والنقل إلى `backend/` |
| ج4 | `gradle.lockfile` يقفل أدوات البناء فيفشل `osv-scan` | **مغلقة** | `build.gradle.kts` الأسطر 56-61: القفل على `*RuntimeClasspath` و`*CompileClasspath` فقط. يحوي الملف الآن 10 إعدادات لـ debug وprofile وrelease والاختبارات، ولا يحوي netty ولا httpclient ولا bouncycastle ولا lint. وosv-scanner نظيف (انظر أعلاه). وبناء `bundleRelease` نجح والقفل مفعّل، فالملف يطابق ما يُحلّ فعلاً. و`banned-package` نجح على الملف الجديد |
| ت7 | تعليق رأس CODEOWNERS يناقض 9.1 | **مغلقة** | صار التعليق يحيل إلى 9.1 و9.2 و9.3 والقرار 13 |
| ت8 | ضوابط أمنية خارج CODEOWNERS | **مغلقة** | أُضيفت 8 مسارات (انظر قسم CODEOWNERS)، وكلها موجودة فعلاً في المستودع. وحُدّث البند 6.5 في `secrets-policy.md` |
| ت9 | نسخ احتياطية لملفات المفاتيح | **مغلقة** | قائمة لواحق محددة (`.bak` و`.orig` و`.old` و`~` و`.1`…) بعد الامتداد، وتسري أيضاً على `key.properties` و`google-services.json`. أُضيف 13 اسماً ممنوعاً و3 مسموحة، منها `notes.jks.md` و`k.jks.md` |
| ت10 | `ERR_SARA` ورقم من 5 خانات يمران كرمز خطأ | **مغلقة** | `logger.ts`: صار `errorCode` من قوائم مغلقة فقط، وهي أسماء errno، و16 رمز `ERR_*` من Node، ورموز `FST_ERR_*` من `fastify.errorCodes`. وأي رمز آخر يُسجَّل `OTHER`. وأُرجئ SQLSTATE إلى BE-02 |
| ت11 | الحارس يرفض `testReleaseUnitTest` وlint | **مغلقة** | صار الحارس يطابق التعبير `^(assemble\|bundle\|install\|package\|sign\|validateSigning)Release(Bundle\|UniversalApk)?$`، وثبت ذلك بالتشغيل الجاف. والدفاع الثاني (`signingConfig = null`) باقٍ |

#### تفصيل FE-م6
- **ملفات المراجعة الثالثة** (`rr4/repo/app/lib/guest/n4.dart` و`n5.dart` و`n6.dart`) على نسخة من `HEAD` في `scratchpad/rr5`:
  - `n4`: ثلاث طبقات تكشفه. اسما `ServicesBinding` و`createBinaryMessenger` ممنوعان، وتعليق `ignore` ممنوع، وفحص الأنواع يجد `BinaryMessenger` في السطرين 5 و6.
  - `n5`: يُكشف بالاسم، وفحص الأنواع يجد `AndroidViewController`.
  - `n6`: يُكشف بالطبقات نفسها.
  - النتيجة: 13 مخالفة. وملف المراجع نفسه صار اختباراً في `architecture_test.dart`.
- **تجارب تجاوز جديدة** (`g1` إلى `g4`):
  - **`g1`:** الحصول على الـ binding دون أي اسم أو نوع ممنوع، بـ `final Object b = SchedulerBinding.instance; final dynamic d = b; d.defaultBinaryMessenger.send(...)`. النوع الثابت `SchedulerBinding` لا يرث `ServicesBinding`، فلا يراه فحص الأنواع. لكن الفحص بالاسم يكشف `defaultBinaryMessenger`، ويرفض `flutter analyze` الملف بـ `avoid_dynamic_calls`.
  - **`g2`:** الصيغة نفسها مع `/// ignore: avoid_dynamic_calls`. المحلل يقبل هذه الصيغة فعلاً ويُسكت التحذير، لكن تعبير `//\s*ignore` في الفحص يطابقها، فتُرفض.
  - **`g3`:** `Function.apply` على أعضاء `Object` عبر `dynamic`. لم يصل إلى شيء ضار.
  - **`g4`:** `SystemChannels.platform` و`List<MethodChannel>` يُكشفان بالاسم وبالنوع.
- **الحكم:** ما يمنع مسار `dynamic` الآن طبقتان معاً: قاعدة `avoid_dynamic_calls` في `analysis_options.yaml`، ومنع تعليقات `ignore`. وهذا كافٍ للإغلاق. لكن ملفي `analysis_options.yaml` خارج CODEOWNERS، فانظر ت12.

## ما لم يُراجَع بعد: `ios-build.yml` و`docs/architecture/size/`

**`.github/workflows/ios-build.yml`: سليم.**
- **التشغيل والصلاحيات:**
  - يعمل بـ `workflow_dispatch` فقط، وليس فحصاً إلزامياً.
  - `permissions: contents: read`، و`persist-credentials: false`.
  - لا أسرار، ولا توقيع (`--no-codesign`).
  - لا تعبيرات `${{ }}` داخل `run`. القيم كلها متغيرات بيئة (`$RUNNER_TEMP` و`$GITHUB_SHA` و`$FLUTTER_VERSION`).
- **التحقق من الأرقام المثبّتة:**
  - **مجموع Flutter:** طابقته بنفسي مع `releases_macos.json` الرسمي. المدخل `stable arm64 flutter_macos_arm64_3.50.1-stable.zip` قيمته `872883d4…c715`، وهي مطابقة. و`macos-15` مشغّل arm64.
  - **`actions/upload-artifact`:** طابقت `cf430e03…` مع `refs/tags/v7.0.2` بـ `git ls-remote`. والإجراء معتمد في `docs/security/dependencies.md`.
  - **`actions/checkout`:** الـ SHA نفسه المستخدم في بقية الـ workflows.
- **التعارض مع app/.flutter-version:** يُفحص قبل التثبيت، والبناء يفشل عند الاختلاف.
- **ما يُرفع:** تقرير الحجم، وملفات القفل إن تغيّرت. أما التطبيق ورموز التصحيح فتبقى في `$RUNNER_TEMP` ولا تُرفع. ولا يدفع الـ workflow شيئاً إلى المستودع.
- **فحوص ما بعد البناء:**
  - `UIBackgroundModes` و`PrivacyInfo.xcprivacy` و`MinimumOSVersion=15.0`.
  - قيمة 15.0 تطابق `IPHONEOS_DEPLOYMENT_TARGET` في الإعدادات الثلاثة في `project.pbxproj`.
  - `stat -f%z` صيغة BSD، وهي صحيحة على macOS.
- **ملاحظات صغيرة:** انظر ت13 وت14.

**`docs/architecture/size/`:**
- **`README.md`:**
  - يصف الـ workflow كما هو منفّذ.
  - ويقول صراحة إن رقم iOS تقريبي، ولا يُعلن به الالتزام بحد 15MB.
  - ويطابق إ19 في ADR-001.
- **`lesson-001-android.md`:**
  - الحساب متسق: الهامش 15,000,000 - 11,746,703 = 3,253,297، وفرق الأصول 4,512,092.
  - تحديث قسم iOS يطابق الـ README.
  - المرجع `lesson-001-ios.md` غير موجود بعد، وهذا متوقع وموثّق ("يُنشأ بعد أول تشغيل").

## ملاحظات جديدة

### حرج
لا يوجد.

### مهم
لا يوجد.

### تحسين (متابعة بعد الدمج)

- **ت12. ملفا `analysis_options.yaml` صارا ضابطاً أمنياً، وهما خارج CODEOWNERS.**
  - **الملفان:** `app/analysis_options.yaml` و`app/packages/core/analysis_options.yaml`.
  - **السبب:** مسار `dynamic` في FE-م6 (`g1`) لا يمنعه فحص الأنواع. يمنعه `avoid_dynamic_calls`، ومعه منع تعليقات `ignore`. وأي تعديل على الملفين يُسقط هذه الطبقة دون أن يلمس مساراً محمياً. ومثل ذلك خفض الخطورة بـ `analyzer: errors: avoid_dynamic_calls: ignore` أو `invalid_use_of_protected_member: ignore`، أو استبعاد `lib/guest/**`.
  - **الحل، واحد من اثنين:**
    1. إضافة الملفين إلى CODEOWNERS وإلى البند 6.5.
    2. أو فحص في `app/tool` يتحقق من وجود `avoid_dynamic_calls`، ومن غياب `errors:` التي تخفض هاتين القاعدتين، ومن عدم استبعاد `lib/guest`.

    ويُستحسن أيضاً أن يرفض فحص الأنواع أي تعبير نوعه `dynamic` في ملفات الضيف، حتى لا يعتمد على المحلل.
  - **المسؤول والموعد:** tech-lead وfrontend-dev، **قبل بدء FE-06**.
- **ت13. `ios-build.yml` يختار «أحدث Xcode مستقر» في الـ image.**
  - **الموضع:** خطوة Select newest stable Xcode.
  - **السبب:** النتيجة تتغير مع تحديث الـ image، فلا يتكرر القياس.
  - **الحل:** تثبيت إصدار Xcode صراحة. ورقم Xcode يُطبع في التقرير، وهذا يكفي اليوم.
  - **المسؤول والموعد:** tech-lead، مع أول تشغيل.
- **ت14. `check_android_manifest.dart` يقبل أي manifest مدمج يجده تحت `build/`.**
  - **السبب:** لا يشترط وجود نسخة `release`. فلو تغيّر مسار مخرجات AGP وبقي manifest قديم لنسخة debug محلياً، لنجح الفحص دون أن يفحص release. وفي CI الخطر منخفض لأن البناء من نسخة نظيفة.
  - **الحل:** في `checkAllMergedManifests` تُعد غياب `release` مخالفة.
  - **المسؤول:** frontend-dev.
- **ت15. نص قديم في `docs/security/secrets-policy.md` السطر 191.**
  - **السبب:** يقول إن `build.gradle.kts` «يسقط إلى توقيع debug إن لم يوجد» ملف التوقيع، والسلوك الفعلي منذ FE-01 هو **الرفض**، إلا مع `HASSALATI_ALLOW_DEBUG_SIGNING=1`.
  - **المسؤول:** tech-lead.
- **ت16. توثيق الحارس في `app/README.md` لا يطابق التنفيذ تماماً.**
  - **السبب:** يذكر `packageRelease*` و`signRelease*` و`installRelease`، بينما التعبير يقبل `Bundle` و`UniversalApk` لاحقتين فقط، و`installRelease` لا توجد دون إعداد توقيع.
  - **الأثر:** لا أثر أمنياً اليوم، لأن كل مهام التغليف الموجودة تُلتقط. لكن عند إضافة flavors (`assembleFreeRelease`) لن يطابق التعبير، ويبقى `signingConfig = null` الدفاع الوحيد.
  - **الحل:** ذكر ذلك في تعليق `build.gradle.kts`، أو جعل التعبير `^(assemble|bundle|package|sign|validateSigning)\w*Release\w*$`.
  - **المسؤول:** frontend-dev.

## تغييرات في المسارات المحمية (CODEOWNERS، البند 9.2 من secrets-policy.md)

| المسار المحمي | الملفات المتغيرة | الحكم |
|---|---|---|
| **`.github/CODEOWNERS` نفسه** | **تغيير في مسارات الملكية: أُضيفت 8 مسارات جديدة**: `/app/android/app/build.gradle.kts`، و`/app/android/app/src/main/kotlin/org/smartmoney/hassalati/MainActivity.kt`، و`/app/android/app/src/main/AndroidManifest.xml`، و`/app/android/app/src/debug/AndroidManifest.xml`، و`/app/android/app/src/profile/AndroidManifest.xml`، و`/app/android/app/src/main/res/xml/data_extraction_rules.xml`، و`/app/ios/Runner/Info.plist`، و`/app/ios/Runner/PrivacyInfo.xcprivacy`. وتغيّر تعليق الرأس (ت7). **لم يُحذف أي مسار، ولم يتغير المالك.** والمسارات الجديدة كلها موجودة. أما `/.gitleaksignore` و`/osv-scanner.toml` فما زالا غير موجودين، وهذا متوقع (لا استثناءات) | سليم، والتغيير توسيع فقط |
| `/.github/` | `scripts/changed-paths.sh` (ج3). ومن `98289cf`، الذي لم يُراجَع قبل الآن: `workflows/ios-build.yml` **جديد** | سليمان. `ios-build.yml` يدخل إجراءً جديداً هو `actions/upload-artifact`، مثبّتاً على SHA تحققت منه ومعتمداً. صلاحياته `contents: read`، ولا أسرار فيه، ولا يُشغَّل إلا يدوياً |
| `/scripts/security/` | `check-forbidden-files.sh` (النمط أوسع، ت9)، و`test-changed-paths.sh` و`test-check-forbidden-files.sh` (حالات مضافة فقط) | سليمة. لم يُرخَ أي فحص |
| `/app/tool/` | `guest_types.dart` (جديد)، و`architecture_checks.dart`، و`platform_checks.dart`، و`check_architecture.dart`، و`check_android_manifest.dart`، و`hassalati_checks.dart`، والاختباران | سليمة. الفحوص أقوى: فحص بالأنواع، ومنع `ignore`، و3 رموز ممنوعة جديدة، وفحص كل manifest مدمج بـ `applicationId` الفعلي، ورفض `<permission>` غير معتمد. والتغيير الوحيد الذي يُرخي شيئاً هو استبدال الثابت `org.smartmoney.hassalati.MainActivity` بـ `<applicationId>.MainActivity` من `output-metadata.json`، وهو مكافئ اليوم ويصح عند تغيير المعرّف |
| `/docs/security/` | `secrets-policy.md` (عدد الحالات، وتغطية CODEOWNERS). ومن `98289cf`: `dependencies.md` (`upload-artifact` وFlutter لـ macOS) | سليمة. وانظر ت15 |
| مسارات المنصتين الجديدة في CODEOWNERS | `app/android/app/build.gradle.kts` (الحارس ت11، والقفل ج4) | سليم |
| `.gitleaks.toml`، و`.githooks/`، و`.gitignore`، و`package-denylist.txt`، و`.github/workflows/` الأخرى | لم تتغير في `bbf9b0a..7f29155` | - |

## الخصوصية ورصيد المحاكاة والأداء وإمكانية الوصول
- **الخصوصية:** لا جمع بيانات جديد، ولا SDK إعلاني أو تتبعي. وتقلّص سطح التسجيل في backend (ت10). وقفل Gradle لم يعد يحوي `analytics-library`، وهي من أداة lint ولم تكن تُشحن.
- **الأسرار:** لا أسرار في الفرق، وgitleaks نظيف على التاريخ.
- **رصيد المحاكاة:** لا مفاهيم مالية حقيقية في النطاق.
- **الأداء وإمكانية الوصول:** لا تغيير في الواجهات. وفحص الأنواع يضيف نحو 4-5 ثوانٍ إلى CI، وهذا مقبول.

## شروط الدمج
- **الدمج في `main`:** لا ملاحظة حرجة ولا مهمة مفتوحة. قبل تفعيل الحماية تبقى إعدادات GitHub في البند 9.1، وهي مسؤولية المؤسس. وosv-scan صار نظيفاً على الفرع.
- **قبل بدء FE-06:** ت12.
- **بعد الدمج:** ت13 إلى ت16، دون موعد ملزم.
