# مراجعة كود: TL-02 (سياسة الأسرار والفحص) وBE-01 (هيكل الخادم)

| البند | القيمة |
|---|---|
| المراجع | code-reviewer |
| التاريخ | 2026-11-29 |
| الفرع | `foundation/lesson-001` |
| الالتزامات | `3b657b2` (TL-02)، و`2fe2b1c` (BE-01) |
| المواصفات | `docs/architecture/tasks-lesson-001.md` (BE-01، TL-02)، و`docs/architecture/adr-000-stack.md` البنود 3 و6 |
| **الحالة** | **مرفوض** (ملاحظتان حرجتان مفتوحتان: لا ينتقل التغيير إلى qa-tester قبل إغلاقهما) |

## ملخص

| الخطورة | العدد |
|---|---|
| حرج | 2 |
| مهم | 7 |
| تحسين | 6 |

العمل في مجمله متين: الإعداد من البيئة فقط ويرفض الإقلاع عند نقص سر، وسياسة المخططات تمنع تسجيل أي مسار ناقص، والـ workflow بصلاحيات قراءة فقط، والإصدارات مثبّتة. لكن **قائمة السماح في السجلات يمكن تجاوزها**، وثبت ذلك بالتشغيل، ومنه مسار داخلي في Fastify نفسه يكتب الرابط الخام في السجل مع الهاتف والاسم المستعار من الاستعلام. هذا يكسر شرط ب8 مباشرة. وفحص أسماء الملفات الممنوعة يمكن تجاوزه بأسماء ملفات غير ASCII، ومنها الأسماء العربية.

## ما شُغّل

| الفحص | النتيجة |
|---|---|
| `npm test` (backend) | 50 اختباراً، كلها ناجحة |
| `npm run lint` | نظيف |
| `npm run typecheck` | نظيف |
| `npm audit --omit=dev` | 0 ثغرات |
| `bash -n` على `.githooks/pre-commit` و`scripts/security/check-forbidden-files.sh` | سليم |
| `shellcheck` | **لم يُشغّل**: غير مثبّت في البيئة، ورُفضت محاولة تشغيله من حزمة منزّلة. يُعاد عند توفره |
| التحقق من `GITLEAKS_SHA256` مقابل `gitleaks_8.30.1_checksums.txt` الرسمي | مطابق |
| التحقق من SHA `actions/checkout@d23441a…` مقابل `git ls-remote` | مطابق لـ `v6.1.0` |
| اختبارات استكشافية للمسجّل وFastify وسكربت الملفات الممنوعة (في مجلد مؤقت خارج المستودع) | انظر ح1 وح2 وم3 |

---

## حرج

### ح1. تجاوز قائمة السماح في السجلات: رسالة الخطأ تُكتب في السجل عند `{ err }` دون رسالة (ب8)

- **الملف:** `backend/src/logger.ts` الأسطر 248-267 (`sanitizeArgs`)، و`hooks.logMethod` في الأسطر 286-292.
- **السبب:** عندما يكون الوسيط الأول كائناً فيه `err` ولا توجد رسالة، يعيد `sanitizeArgs` القيمة `[fields]` وما زال المفتاح `err` فيها. ثم تنفّذ دالة `write` في pino ما يلي قبل `formatters.log`: `if (msg === undefined && obj[messageKey] === undefined && obj[errorKey]) msg = obj[errorKey].message`. فتصل رسالة الخطأ كما هي إلى الحقل `msg`، ولا يمر هذا الحقل على `isAllowedMessage`. ثبت ذلك بالتشغيل:
  ```
  log.error({ err: new Error('nickname=Sara phone=+9647701234567') })
  => {"level":"error",...,"errorType":"Error","msg":"nickname=Sara phone=+9647701234567"}
  log.error({ err: { message: 'otp 123456 email a@b.c' } })
  => {"level":"error",...,"msg":"otp 123456 email a@b.c"}
  ```
- **مسار داخلي في Fastify يستغل هذه الثغرة دون أي خطأ منا:** في `node_modules/fastify/lib/reply.js` السطر 162 يُستدعى `this.log.warn({ err: new FST_ERR_REP_ALREADY_SENT(this.request.url, ...) })` دون رسالة. ويحتوي نص هذا الخطأ الرابط الخام مع الاستعلام. جرّبته بمسار يستدعي `reply.send` مرتين، فخرج في السجل:
  ```
  {"level":"warn",...,"errorType":"FastifyError","errorCode":"FST_ERR_REP_ALREADY_SENT",
   "msg":"Reply was already sent, did you forget to \"return reply\" in \"/v1/twice?phone=9647701234567&nickname=Sara\" (GET)?"}
  ```
  أي أن خطأ برمجة شائعاً (نسيان `return reply`) يكتب بيانات الوسيلة والاسم المستعار في السجلات.
- **الاختبارات لا تغطي الحالة:** `test/logging.test.ts` السطر 53 يختبر `{ err }` **مع** رسالة فقط. وجملة README «error messages and stacks are never logged» غير صحيحة حالياً.
- **الحل المقترح:**
  1. في `sanitizeArgs` تُصفّى الحقول قبل وصولها إلى pino، فلا يصل إليه أي مفتاح غير مسموح، ومنها `err`: `fields = filterLogFields({ ...obj, ...errorFields(obj['err']) })`. وتُمرّر رسالة دائماً، فإن لم توجد رسالة يُمرّر `REDACTED_MESSAGE` بدل ترك `msg` فارغة.
  2. إضافة اختبارات تغطي: `{ err }` دون رسالة، و`{ err: { message } }`، و`{ msg: '...' }`، ومساراً يرسل الرد مرتين ثم يتحقق من خلو السجل من القيم الحساسة في الاستعلام.
  3. تصحيح README بعد الإصلاح.

### ح2. تجاوز `check-forbidden-files.sh` بأسماء ملفات غير ASCII أو فيها علامات اقتباس أو مسافات جدولة

- **الملف:** `scripts/security/check-forbidden-files.sh` الأسطر 16-22.
- **السبب:** الأوامر `git diff --cached --name-only` و`git ls-files` و`git log --name-only` تُشغَّل بالإعداد الافتراضي `core.quotePath=true`، فيحيط git كل اسم فيه حرف غير ASCII أو علامة اقتباس أو tab بعلامتي اقتباس ويهرّبه. فينتهي الاسم بـ `"` لا بـ `.jks`، ويفشل المرساة `$` في `FORBIDDEN_REGEX`. ثبت ذلك في مستودع تجريبي: من بين `upload key.jks` و`مفتاح.jks` و`a"b.p12` و`tab<TAB>x.pem` و`UPLOAD.JKS` و`Key.Properties`، **لم يُرفض إلا `upload key.jks`**. الأسماء التي فيها مسافات تُكتشف، لكن غيرها لا يُكتشف.
- **الأثر:** هذا السكربت هو الحاجز الوحيد أمام الملفات الثنائية، لأن gitleaks لا يكتشف `.jks` و`.p12` الثنائية. والأسماء العربية متوقعة في مشروعنا. فمخزن توقيع اسمه عربي يمر من الخطاف ومن CI ومن الفحص الأسبوعي دون أي تنبيه.
- **الحل المقترح:** استخدام `git -c core.quotePath=false` مع `-z` ومعالجة الأسماء مفصولة بـ NUL، مثلاً `git diff --cached --name-only -z --diff-filter=ACMRT | grep -zEi "$FORBIDDEN_REGEX" | grep -zEvi "$ALLOWED_REGEX"`، والأمر نفسه في `ls-files -z` و`log -z`. والمطابقة دون حساسية لحالة الأحرف (`-i`)، انظر م6. وإضافة اختبار للسكربت بأسماء عربية وبعلامات اقتباس وبمسافات وبأحرف كبيرة.

---

## مهم

### م1. طلب الدمج يستطيع تعطيل فحص الأسرار عليه
- **الملفات:** `.github/workflows/secrets-scan.yml` الأسطر 49-51، و`.gitleaks.toml`، و`scripts/security/check-forbidden-files.sh`.
- **السبب:** حدث `pull_request` يشغّل نسخة الـ workflow الموجودة في رأس الطلب، مع `.gitleaks.toml` والسكربت من الطلب نفسه. ويقرأ gitleaks تلقائياً ملف `.gitleaksignore` من جذر المستودع. فيستطيع الطلب نفسه أن يضيف allowlist أو بصمة تجاهل، أو يعدّل السكربت، أو يضيف `--exit-code 0`، فيمر الفحص الإلزامي «ناجحاً». وتقول السياسة (6.4) إن هذا من صلاحية tech-lead وحده، لكن لا شيء يفرض ذلك تقنياً.
- **الحل:** إضافة `.github/CODEOWNERS` يجعل `.github/` و`.gitleaks.toml` و`.gitleaksignore` و`scripts/security/` و`.githooks/` ملكاً لـ tech-lead، وتفعيل «Require review from Code Owners» في حماية `main` (يُضاف إلى البند 9 في السياسة). والأفضل أيضاً أن تقرأ مهمة CI ملف الإعداد من الفرع الأساسي (`git show "$BASE_SHA":.gitleaks.toml`)، وأن تفشل إن أضاف الطلب `.gitleaksignore` أو عدّله.

### م2. قد لا يُنفَّذ الفحص الأسبوعي الكامل
- **الملف:** `.github/workflows/secrets-scan.yml` الأسطر 14-16 و79-81 و84.
- **السبب 1:** خطوة `git fetch origin` تأتي بعد checkout بـ `persist-credentials: false`، فلا توجد بيانات اعتماد. في مستودع خاص يفشل الجلب، فلا يعمل gitleaks على التاريخ الكامل، وتُفتح issue فشل كل أسبوع دون فحص حقيقي. والخطوة زائدة أصلاً، لأن `fetch-depth: 0` يجلب كل الفروع.
- **السبب 2:** `concurrency: secrets-scan-${{ github.ref }}` مع `cancel-in-progress: true` يجعل الدفع إلى `main` يلغي الفحص الأسبوعي الجاري على `refs/heads/main`. ومهمة الإبلاغ مشروطة بـ `failure()`، والإلغاء لا يُعد فشلاً، فيضيع الفحص الأسبوعي دون أن يعرف أحد.
- **الحل:** حذف خطوة `git fetch`. وجعل المجموعة `secrets-scan-${{ github.event_name }}-${{ github.ref }}`، أو حصر `cancel-in-progress` في `pull_request`. وجعل شرط الإبلاغ `failure() || cancelled()`.

### م3. جسم طلب DELETE يصل إلى المعالج دون تحقق
- **الملف:** `backend/src/route-policy.ts` الأسطر 40-47.
- **السبب:** السياسة تمنع مخطط body لأي طريقة غير POST وPUT وPATCH، لكن Fastify يحلّل جسم JSON في DELETE (وOPTIONS). فيصل الجسم إلى `request.body` دون أي مخطط. ثبت ذلك بالتشغيل: `DELETE /v1/del` بجسم `{nickname, phone}` وصل كما هو إلى المعالج (200). وBE-08 سيضيف مسارات حذف، فيُخرق معيار «التحقق بمخطط لكل مسار» وشرط «المخطط يرفض الحقول غير المعرّفة».
- **الحل:** خطاف `preValidation` عام يرفض بـ 400 أي جسم في طريقة لا تقبله (أو `content-length > 0`)، أو إلزام DELETE بمخطط جسم مغلق صريح. مع اختبار.

### م4. التبعيات الجديدة لم يراجعها tech-lead (TL-03 لم يُنجز)
- **الملفات:** `backend/package.json` و`backend/package-lock.json`.
- **السبب:** BE-01 يعتمد على TL-03، لكن `docs/security/dependencies.md` غير موجود. والحزم `fastify` و`pino` و`eslint` و`typescript-eslint` و`yaml` و`@types/node` و`typescript` غير مسجّلة ولا معتمدة، ولا يوجد فحص قائمة منع أو `osv-scanner` في CI. لم أجد فيها أي SDK إعلاني أو تتبعي، وnpm audit نظيف، لكن الاعتماد من صلاحية tech-lead وحده.
- **الحل:** لا يُدمج التغيير قبل أن يسجّل tech-lead الحزم ويعتمدها ضمن TL-03.

### م5. CI الخادم غير مفعّل، فمعيار «CI» في BE-01 لم يتحقق
- **الملف:** `backend/ci/backend.yml` السطر 36 (`actions/setup-node@PIN_COMMIT_SHA`).
- **السبب:** الملف مسودة خارج `.github/workflows/`، فلا يُشغّل شيء من الاختبارات أو lint أو audit على طلبات الدمج. والقرار الموثّق صحيح (`.github/` ملك tech-lead)، لكن المعيار يبقى مفتوحاً.
- **الحل:** ينقله tech-lead إلى `.github/workflows/backend.yml` بعد تثبيت `setup-node` على SHA مراجَع، ويجعل المهمة فحصاً إلزامياً. حتى يتم ذلك يُعد BE-01 غير مكتمل.

### م6. فحص الأسماء حساس لحالة الأحرف ولا يغطي كل أنماط `.gitignore`
- **الملف:** `scripts/security/check-forbidden-files.sh` السطر 10.
- **السبب:** `UPLOAD.JKS` و`Key.Properties` و`Release.KEYSTORE` تمر (ثبت بالتشغيل). والمجلد `secrets/` موجود في `.gitignore` لكنه غائب عن السكربت. والأسماء من نوع `prod.env` و`secrets.env` لا يلتقطها أي من الاثنين. والسياسة تقول إن السكربت يرفض الملفات «حتى لو أُضيفت بـ `git add -f`»، فيجب أن يغطي على الأقل كل ما في قسم الأسرار من `.gitignore`.
- **الحل:** `grep -Ei`، وإضافة `(^|/)secrets/` و`[^/]*\.env$` إلى النمط، وأيضاً `*.tfstate.*` التي يغطيها `.gitignore` بصيغة أوسع من السكربت.

### م7. الأخطاء غير الملتقطة على مستوى العملية تتجاوز المسجّل
- **الملف:** `backend/src/server.ts`.
- **السبب:** لا يوجد معالج لـ `uncaughtException` و`unhandledRejection`. فسلوك Node الافتراضي يطبع رسالة الخطأ والمكدّس كاملين إلى stderr، وstderr يُجمع عادة مع السجلات في منصة التشغيل. وبهذا تخرج أي بيانات موجودة في رسالة خطأ خارج قائمة السماح (ب8). الخطر محدود الآن، لكنه سيكبر مع BE-02 وما بعدها، مثلاً أخطاء pg التي تتضمن قيم الصفوف.
- **الحل:** معالجان يكتبان `errorFields(err)` فقط عبر المسجّل، ثم ينهيان العملية بـ `exitCode = 1`، مع اختبار عبر عملية فرعية كما في `startup.test.ts`.

---

## تحسين

### ت1. التحقق من قيم الحقول المسموحة عام أكثر من اللازم
`backend/src/logger.ts` السطر 31 (`SAFE_STRING`): يقبل أي سلسلة من أرقام فقط، ويقبل `%`. فلو وُضعت قيمة OTP أو هاتف دون `+` أو اسم مستعار مرمّز في `host` أو `ip` أو `route` بالخطأ، تمر القيمة. **الاقتراح:** تحقق خاص بكل مفتاح: `ip` عبر `net.isIP`، و`reqId` بصيغة UUID، و`route` من قائمة القوالب المسجّلة أو `unmatched`، و`method` من قائمة مغلقة.

### ت2. علامة القيم النائبة حساسة لحالة الأحرف
`backend/src/config.ts` السطر 128: يكشف `CHANGE_ME` فقط، فتمر `change_me` و`ChangeMe`. **الاقتراح:** مطابقة دون حساسية لحالة الأحرف.

### ت3. أخطاء 4xx الأخرى كلها تصبح 400
`backend/src/app.ts` الأسطر 39-53: الرموز 405 و408 و429 تتحول إلى `400 bad_request`. وسيحتاج BE-03 إلى 429 واضح لحدود OTP. **الاقتراح:** إضافة `rate_limited` و`method_not_allowed` إلى `ERROR_CODES` و`openapi.yaml` قبل BE-03.

### ت4. الـ allowlist العام يستثني `.gitleaks.toml` كله من الفحص
`.gitleaks.toml` الأسطر 93-95: أي سر يُكتب في هذا الملف لا يُفحص. **الاقتراح:** استثناء على مستوى القواعد بـ `regexes` تطابق أسطر الأنماط فقط، أو الاكتفاء بـ CODEOWNERS (م1).

### ت5. الخطاف لا يتحقق من إصدار gitleaks، ومرشّح التغيير يتجاهل تغيير النوع
- `.githooks/pre-commit` السطر 11: يتحقق من وجود gitleaks فقط، ولا يتحقق من أنه الإصدار 8.30.1 المعتمد في السياسة. والإصدارات القديمة قد لا تدعم `gitleaks git --pre-commit --staged` أو القواعد نفسها. **الاقتراح:** مقارنة ناتج `gitleaks version`.
- `--diff-filter=ACMR` في السكربت لا يشمل `T`، أي تحويل رابط رمزي إلى ملف. **الاقتراح:** `ACMRT`.

### ت6. تعبيرات `${{ }}` مكتوبة داخل أوامر `run`
`.github/workflows/secrets-scan.yml` الأسطر 46 و96: `${{ github.event_name }}` و`${{ github.repository }}` قيمهما آمنة حالياً، لكن النمط المعتمد في الملف نفسه هو تمرير القيم عبر `env`. **الاقتراح:** نقلهما إلى `env` للاتساق، ولتجنب نسخ هذا النمط لاحقاً مع قيم يتحكم بها المستخدم.

---

## ما تحققت منه ووجدته سليماً

- **رفض الإقلاع عند نقص سر:** `loadConfig` يرفض `DATABASE_URL` إذا كان مفقوداً أو فارغاً أو يحتوي `CHANGE_ME`، ويرفض قيمة الاختبار خارج `APP_ENV=test`. و`APP_ENV` إلزامي، والقيم الرقمية خارج الحدود ترفض الإقلاع بدل أن تأخذ القيمة الافتراضية بصمت. والرسائل تذكر أسماء المتغيرات دون قيمها. ويختبر `startup.test.ts` ذلك عبر عملية فعلية (رمز خروج 1).
- **مخططات المسارات:** خطاف `onRoute` يمنع تسجيل أي مسار ينقصه مخطط استعلام مغلق، أو مخطط params مع المعاملات، أو body مغلق في POST وPUT وPATCH، أو ردود 2xx و4xx و5xx (تحققت بمسار مخالف ففشل الإقلاع). وAjv يعمل دون حذف للحقول ودون تحويل للأنواع. باستثناء DELETE (م3).
- **الحدود والمهلات:** `bodyLimit` و`requestTimeout` و`connectionTimeout` و`keepAliveTimeout` من الإعداد بحدود دنيا وقصوى، ومختبرة على خادم HTTP الفعلي. والطلبات JSON فقط (415 لغيرها).
- **السجلات في المسار العادي:** `disableRequestLogging`، ويُسجّل قالب المسار لا الرابط الخام، و`requestIdHeader: false` (فلا يحقن العميل `reqId`)، وتصفية ارتباطات child، ومسلسلات req وres وerr معطّلة. وحالات `{err}, msg` و`Error` وحدها والاستيفاء (`%s`) كلها محجوبة.
- **رصيد المحاكاة:** لا مفاهيم مالية حقيقية في `openapi.yaml`، ويوجد اختبار لذلك. ولا SDK تحليلات أو إعلانات.
- **الـ workflow:** `permissions: contents: read` على المستوى الأعلى، و`issues: write` لمهمة الإبلاغ وحدها، و`persist-credentials: false`. والـ checkout مثبّت على SHA تحققت منه، وgitleaks مثبّت بمجموع SHA-256 مطابق للرسمي. ولا يُرفع التقرير كـ artifact، ويُستخدم `--redact`.
- **الأسرار في الفرق:** لا أسرار حقيقية. `.env.example` بقيم نائبة فقط، وقيم الاختبار تحمل العلامة `test-only-not-a-secret`. والنتيجتان اللتان ذكرهما سجل الفحوص في السياسة (`config.test.ts` السطران 62 و71) عولجتا في الالتزام.

## شرط إعادة المراجعة

إغلاق ح1 وح2 مع اختبارات تثبت الإغلاق، ثم إعادة المراجعة. والملاحظات م1 وم4 وم5 تحتاج إجراء من tech-lead، ويجب إغلاقها قبل الدمج في `main`، لكنها لا تمنع وحدها الانتقال إلى qa-tester.
