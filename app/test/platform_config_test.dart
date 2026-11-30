import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/checks/src/platform_checks.dart';

void main() {
  final appRoot = Directory.current;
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
      expect(checkMergedManifest(bad), hasLength(2));
    });

    test('النسخ الاحتياطي مفعّل يُرفض', () {
      final bad = ok.replaceFirst('allowBackup="false"', 'allowBackup="true"');
      expect(checkMergedManifest(bad), hasLength(1));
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

  test('Gradle: minSdk 26 وR8', () {
    final gradle = read('android/app/build.gradle.kts');
    expect(checkAndroidGradle(gradle), isEmpty);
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
}
