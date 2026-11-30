# تقارير الحجم (ش9، ADR-001 س1 وإ17 وإ19)

| الملف | المحتوى |
|---|---|
| `lesson-001-android.md` | Android arm64-v8a بـ `bundletool get-size total`. هذا هو حجم التنزيل المعتمد للحد (15,000,000 بايت) |
| `lesson-001-ios.md` | iOS. يُنشأ بعد أول تشغيل لـ `ios-build`. وهو **تقريبي** حتى يتوفر حساب Apple Developer (إ19) |

كل قياس جديد يُضاف صفاً في جدول «السجل» في ملف المنصة، ولا يُستبدل القديم.

## Android
يقيسه frontend-dev محلياً بـ `app/tool/size/measure_android_size.sh`، بالهيكل وحده (`--no-sample-assets`) ومع أصول العيّنة. وينقل الأرقام من `app/build/size/` إلى `lesson-001-android.md`.

## iOS: سير العمل `ios-build` (يدوي فقط)

`.github/workflows/ios-build.yml` يعمل على مشغّل `macos-15` في GitHub Actions، لأن المشروع لا يملك جهاز Mac. **لا يعمل تلقائياً أبداً**: دقائق macOS في المستودعات الخاصة تُحسب بعشرة أضعاف دقائق Linux.

**ما يفعله:**
1. يثبّت Flutter 3.50.1 من الأرشيف الرسمي (arm64) مع تحقق SHA-256، ويعطّل telemetry، ويختار أحدث Xcode مستقر في الـ image.
2. `flutter pub get --enforce-lockfile`، ثم `flutter analyze`.
3. `flutter build ios --release --no-codesign`، بالتعتيم ورموز التصحيح خارج المستودع، كبناء الإصدار.
4. يتحقق في `Runner.app` المبني من ثلاثة أمور:
   - لا `UIBackgroundModes`.
   - `PrivacyInfo.xcprivacy` موجود وصالح.
   - `MinimumOSVersion` = 15.0.
5. يحسب الحجم **التقريبي** للعناصر الأربعة: `Runner.app` غير مضغوط، وملف zip منه، و`App.framework`، و`Flutter.framework`.
6. إن أنشأ البناء `ios/Podfile.lock` أو `Package.resolved` أو غيّرهما، يرفعهما كـ artifact ليلتزمهما frontend-dev. **لا يدفع شيئاً إلى المستودع.**

**التشغيل (المؤسس):**
1. في GitHub افتح المستودع، ثم **Actions**.
2. من القائمة اليسرى اختر **ios-build**.
3. **Run workflow**، واختر الفرع، ثم **Run workflow**. يستغرق عادة 15-30 دقيقة، والحد 45.
4. عند الانتهاء افتح التشغيل:
   - **Summary** فيه جدول الحجم ونتيجة فحص ملفات القفل.
   - **Artifacts**: `ios-size-report` دائماً، و`ios-lockfiles` إن نشأ ملف قفل أو تغيّر.
5. أرسل الرابط أو ملف `ios-size-report` إلى tech-lead ليُدوَّن في `lesson-001-ios.md`. وإن ظهر `ios-lockfiles` فأرسله إلى frontend-dev ليلتزمه في طلب دمج.

**متى يُشغّل:** بعد كل تغيير في تبعيات التطبيق ذات كود أصلي، وفي FE-03 بالمحتوى الحقيقي، وقبل كل إصدار تجريبي. لا عند كل طلب دمج.

**حدود الرقم:** الحجم هنا ليس حجم التنزيل من App Store. لا App Thinning لكل جهاز، ولا تشفير FairPlay، ولا ضغط المتجر. **zip الـ Runner.app أقرب تقريب متاح**، لكن فرقه عن الرقم الحقيقي غير معروف حتى نقارنه بأول قياس App Thinning. فلا يُستخدم وحده لإعلان الالتزام بحد 15MB على iOS. القياس الدقيق ينتظر حساب Apple Developer (ADR-001 إ19).
