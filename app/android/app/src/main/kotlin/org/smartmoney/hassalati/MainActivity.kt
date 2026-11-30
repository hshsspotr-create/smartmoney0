package org.smartmoney.hassalati

import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    // لا يحفظ المحرك أي بيانات استعادة حالة في onSaveInstanceState ولا يستعيدها،
    // فلا تبقى حالة (ومنها حالة الضيف) بعد إنهاء العملية (ف1، ADR-001 س10، مراجعة FE-01 م2).
    // يفحص وجوده app/tool (checkMainActivity).
    override fun shouldRestoreAndSaveState(): Boolean = false
}
