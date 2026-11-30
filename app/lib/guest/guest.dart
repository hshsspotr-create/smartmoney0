/// وحدة وضع الضيف (FE-06). فارغة في FE-01.
///
/// **حدود الاستيراد (ADR-000 البند 1، يفحصها `app/tool` في CI):** كل ملف هنا،
/// وكل ملف يصل إليه بأي سلسلة import/export/part:
/// - لا يصل إلى `package:core/storage` أو `package:core/sync` أو `package:core/api`.
/// - لا يستورد إلا مكتبات **قائمة السماح** (`guestAllowedPackages`
///   و`guestAllowedDartLibraries`)، فلا `dart:io` ولا أي حزمة شبكة أو تخزين.
/// - لا يستخدم واجهات SDK تفتح شبكة أو قناة أصلية أو تخزيناً
///   (`NetworkImage` و`Image.network` و`MethodChannel` و`HttpOverrides`...).
///
/// هذا فحص وقت البناء وطبقة حماية إضافية. **الضمان النهائي** هو اختبارات FE-06
/// وقت التشغيل: صفر كتابة على التخزين، وعميل HTTP يفشل عند أي استدعاء.
/// يحصل الضيف على محرك الدرس مع `InMemoryProgressSink` فقط.
library;
