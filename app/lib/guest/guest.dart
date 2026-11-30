/// وحدة وضع الضيف (FE-06). فارغة في FE-01.
///
/// **حدود الاستيراد (ADR-000 البند 1، تُفحص في CI عبر `tool/checks`):**
/// لا يصل أي ملف هنا، مباشرة أو عبر سلسلة استيراد، إلى `package:core/storage`
/// أو `package:core/sync` أو `package:core/api`، ولا إلى حزم الشبكة
/// (`http`، `dio`، `web_socket_channel`...) ولا إلى `dart:io`.
/// يحصل الضيف على محرك الدرس مع `InMemoryProgressSink` فقط.
library;
