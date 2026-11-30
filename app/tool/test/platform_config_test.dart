import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hassalati_tool/hassalati_checks.dart';

void main() {
  // `flutter test` يُشغَّل من `app/tool/`.
  final appRoot = Directory.current.parent;
  String read(String rel) => File('${appRoot.path}/$rel').readAsStringSync();

  test('إعداد المنصتين في المصدر سليم', () {
    expect(runSourcePlatformChecks(appRoot), isEmpty);
  });

  test('الـ manifest المصدر يصرّح بإذنين فقط', () {
    final manifest = read('android/app/src/main/AndroidManifest.xml');
    expect(declaredPermissions(manifest).toSet(), allowedAndroidPermissions);
    expect(
      declaredPermissions(manifest, includeRemoved: true),
      contains(adIdPermission),
    );
  });

  group('الـ manifest المدمج', () {
    const ok = '''
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="x">
    <uses-sdk android:minSdkVersion="26" android:targetSdkVersion="36" />
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />
    <application android:allowBackup="false" android:fullBackupContent="false"
        android:dataExtractionRules="@xml/data_extraction_rules"
        android:enableOnBackInvokedCallback="true">
        <activity android:name="x.MainActivity" android:exported="true" />
    </application>
</manifest>''';

    test('سليم', () => expect(checkMergedManifest(ok), isEmpty));

    test('إذن إضافي من مكتبة يُرفض', () {
      final bad = ok.replaceFirst(
        '<application',
        '<uses-permission android:name="android.permission.READ_CONTACTS"/>\n<application',
      );
      expect(checkMergedManifest(bad), hasLength(1));
    });

    test('AD_ID باقٍ يُرفض', () {
      final bad = ok.replaceFirst(
        '<application',
        '<uses-permission android:name="$adIdPermission"/>\n<application',
      );
      final v = checkMergedManifest(bad);
      expect(v, hasLength(1));
      expect(v.single.message, contains('AD_ID'));
    });

    test('النسخ الاحتياطي مفعّل يُرفض', () {
      final bad = ok.replaceFirst('allowBackup="false"', 'allowBackup="true"');
      expect(checkMergedManifest(bad), hasLength(1));
    });

    test('مكوّن تضيفه مكتبة دون مراجعة يُرفض (ت2)', () {
      final bad = ok.replaceFirst(
        '</application>',
        '<service android:name="com.vendor.tracking.SyncService"/>\n</application>',
      );
      expect(checkMergedManifest(bad), hasLength(1));
    });

    test(
      'إذن داخل تعليق XML لا يُحسب، وقيمة في تعليق لا تُخفي الحقيقية (ت1)',
      () {
        final commented = ok.replaceFirst(
          '<application',
          '<!-- <uses-permission android:name="android.permission.CAMERA"/> -->\n<application',
        );
        expect(checkMergedManifest(commented), isEmpty);
        final hidden = ok
            .replaceFirst('allowBackup="false"', 'allowBackup="true"')
            .replaceFirst(
              '<application',
              '<!-- <application android:allowBackup="false" android:fullBackupContent="false" '
                  'android:dataExtractionRules="@xml/x" android:enableOnBackInvokedCallback="true"> -->\n<application',
            );
        expect(checkMergedManifest(hidden), hasLength(1));
      },
    );

    test('إذن androidx الداخلي بمستوى signature مقبول، وبغيره يُرفض', () {
      const perm = 'x.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION';
      final withSig = ok.replaceFirst(
        '<application',
        '<permission android:name="$perm" android:protectionLevel="signature" />\n'
            '<uses-permission android:name="$perm" />\n<application',
      );
      expect(checkMergedManifest(withSig), isEmpty);
      final notSig = withSig.replaceFirst('"signature"', '"normal"');
      // uses-permission مرفوض، و<permission> غير معتمد.
      expect(checkMergedManifest(notSig), hasLength(2));
      final otherPkg = ok.replaceFirst(
        '<application',
        '<permission android:name="y.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION" android:protectionLevel="signature" />\n'
            '<uses-permission android:name="y.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION" />\n<application',
      );
      final v = checkMergedManifest(otherPkg);
      expect(v, hasLength(2));
      expect(v.first.message, contains('يعرّفه تطبيق أو حزمة أخرى'));
    });

    test('ملحق ج: applicationId الفعلي لكل نسخة، لا ثابت', () {
      // نسخة بلاحقة .debug: الاستثناء يتبع المعرّف الفعلي.
      final debug = ok
          .replaceFirst('package="x"', 'package="x.debug"')
          .replaceFirst('x.MainActivity', 'x.debug.MainActivity')
          .replaceFirst(
            '<application',
            '<permission android:name="x.debug.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION" android:protectionLevel="signature" />\n'
                '<uses-permission android:name="x.debug.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION" />\n<application',
          );
      expect(checkMergedManifest(debug, applicationId: 'x.debug'), isEmpty);
      // اسم الإصدار الأساسي في نسخة debug إذنٌ لحزمة أخرى.
      final stale = debug.replaceAll(
        'x.debug.DYNAMIC_RECEIVER',
        'x.DYNAMIC_RECEIVER',
      );
      expect(
        checkMergedManifest(stale, applicationId: 'x.debug'),
        hasLength(2),
      );
      // package لا يطابق applicationId المعلن.
      expect(checkMergedManifest(ok, applicationId: 'y'), isNotEmpty);
    });

    test('ملحق ج: إذن جديد يوقف البناء ويحيل إلى privacy-officer', () {
      final bad = ok.replaceFirst(
        '<application',
        '<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>\n<application',
      );
      final v = checkMergedManifest(bad);
      expect(v, hasLength(1));
      expect(v.single.message, contains('privacy-officer'));
      final foreign = ok.replaceFirst(
        '<application',
        '<uses-permission android:name="com.vendor.permission.READ"/>\n<application',
      );
      expect(
        checkMergedManifest(foreign).single.message,
        contains('privacy-officer'),
      );
    });

    test('الـ manifests المدمجة الحقيقية لكل نسخة (بعد البناء)', () {
      final all = findMergedManifests(appRoot);
      if (all.isEmpty) return;
      expect(all.every((m) => m.applicationId != null), isTrue);
      expect(checkAllMergedManifests(appRoot), isEmpty);
    });

    test('minSdk مختلف يُرفض', () {
      final bad = ok.replaceFirst('minSdkVersion="26"', 'minSdkVersion="24"');
      expect(checkMergedManifest(bad), hasLength(1));
    });
  });

  test('قواعد استخراج البيانات تستثني كل النطاقات في القسمين', () {
    final xml = read('android/app/src/main/res/xml/data_extraction_rules.xml');
    expect(checkDataExtractionRules(xml), isEmpty);
    final missing = xml.replaceFirst(
      '<exclude domain="sharedpref" path="." />',
      '',
    );
    expect(checkDataExtractionRules(missing), hasLength(1));
    final include = xml.replaceFirst(
      '<cloud-backup>',
      '<cloud-backup><include domain="file" path="."/>',
    );
    expect(checkDataExtractionRules(include), hasLength(1));
  });

  test('Gradle: minSdk 26 وR8 وحارس توقيع debug', () {
    final gradle = read('android/app/build.gradle.kts');
    expect(checkAndroidGradle(gradle), isEmpty);
    // ت1: قيمة صحيحة في تعليق لا تُخفي قيمة خاطئة.
    expect(
      checkAndroidGradle(
        gradle.replaceFirst(
          'minSdk = 26',
          '// minSdk = 26\n        minSdk = 24',
        ),
      ),
      hasLength(1),
    );
    // م3: إزالة الحارس تُرفض.
    expect(
      checkAndroidGradle(
        gradle.replaceAll('HASSALATI_ALLOW_DEBUG_SIGNING', 'X'),
      ),
      hasLength(1),
    );
    expect(
      checkAndroidGradle(
        gradle.replaceFirst('minSdk = 26', 'minSdk = flutter.minSdkVersion'),
      ),
      hasLength(1),
    );
    expect(
      checkAndroidGradle(
        gradle.replaceFirst(
          'isMinifyEnabled = true',
          'isMinifyEnabled = false',
        ),
      ),
      hasLength(1),
    );
  });

  test('iOS: الهدف 15.0 في كل الإعدادات ولا UIBackgroundModes', () {
    final pbx = read('ios/Runner.xcodeproj/project.pbxproj');
    final plist = read('ios/Runner/Info.plist');
    expect(checkIosProject(pbx, plist), isEmpty);
    expect(
      checkIosProject(
        pbx.replaceFirst(
          'IPHONEOS_DEPLOYMENT_TARGET = 15.0;',
          'IPHONEOS_DEPLOYMENT_TARGET = 14.0;',
        ),
        plist,
      ),
      hasLength(1),
    );
    expect(
      checkIosProject(
        pbx,
        plist.replaceFirst(
          '<dict>',
          '<dict><key>UIBackgroundModes</key><array/>',
        ),
      ),
      hasLength(1),
    );
  });

  test('MainActivity: shouldRestoreAndSaveState() = false (م2)', () {
    final kt = read(
      'android/app/src/main/kotlin/org/smartmoney/hassalati/MainActivity.kt',
    );
    expect(checkMainActivity(kt), isEmpty);
    expect(
      checkMainActivity(
        kt.replaceFirst(
          RegExp(r'override fun shouldRestoreAndSaveState[^\n]*'),
          '',
        ),
      ),
      hasLength(1),
    );
    expect(
      checkMainActivity(
        'class MainActivity : FlutterActivity() {\n'
        '    // override fun shouldRestoreAndSaveState(): Boolean = false\n'
        '}\n',
      ),
      hasLength(1),
    );
  });

  test('iOS: restorationIdentifier ممنوع في Runner (م2)', () {
    final dir = Directory.systemTemp.createTempSync('fe01_ios_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final runner = Directory('${dir.path}/ios/Runner')
      ..createSync(recursive: true);
    File('${runner.path}/Main.storyboard').writeAsStringSync(
      '<viewController restorationIdentifier="main" id="BYZ"/>',
    );
    File('${runner.path}/A.swift')
        .writeAsStringSync('// restorationIdentifier\nlet x = 1\n');
    expect(checkIosRestoration(runner), hasLength(1));
    expect(
      checkIosRestoration(Directory('${appRoot.path}/ios/Runner')),
      isEmpty,
    );
  });

  test('PrivacyInfo.xcprivacy: لا تتبع ولا بيانات مجمّعة (ت9)', () {
    final plist = read('ios/Runner/PrivacyInfo.xcprivacy');
    expect(checkPrivacyManifest(plist), isEmpty);
    expect(checkPrivacyManifest(null), hasLength(1));
    expect(
      checkPrivacyManifest(
        plist.replaceFirst(
          RegExp(r'<key>NSPrivacyTracking</key>\s*<false/>'),
          '<key>NSPrivacyTracking</key><true/>',
        ),
      ),
      hasLength(1),
    );
  });
}
