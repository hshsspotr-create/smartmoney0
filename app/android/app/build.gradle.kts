import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// توقيع الإصدار: ملف خصائص **خارج المستودع** يُحدَّد مساره بمتغير البيئة
// HASSALATI_SIGNING_PROPERTIES (TL-02). المفاتيح: storeFile وstorePassword
// وkeyAlias وkeyPassword.
// دون المتغير **يُرفض** أي بناء release (مراجعة FE-01 م3)، إلا مع
// HASSALATI_ALLOW_DEBUG_SIGNING=1 الذي يضبطه سكربتا قياس الحجم وبناء التحقق في
// tool/ci.sh فقط. الناتج حينها موقّع بمفتاح debug ولا يُرفع إلى المتجر ولا يُوزّع.
val signingPropertiesPath: String? =
    System.getenv("HASSALATI_SIGNING_PROPERTIES")?.takeIf { it.isNotBlank() }
val releaseSigning: Properties? =
    signingPropertiesPath?.let { path ->
        val file = file(path)
        require(file.isFile) { "HASSALATI_SIGNING_PROPERTIES does not point to a file" }
        Properties().apply { FileInputStream(file).use { load(it) } }
    }

val allowDebugSigning: Boolean = System.getenv("HASSALATI_ALLOW_DEBUG_SIGNING") == "1"
// الحارس مربوط بالـ variant لا باسم المهمة المطلوبة (المراجعة الثانية ت2): أي مهمة في
// الرسم البياني تغلّف أو توقّع حزمة release في هذا المشروع تُفشل البناء دون ملف توقيع،
// إلا مع العلم الصريح. `assemble` و`build` و`bundle` تجرّ assembleRelease أو bundleRelease
// إلى الرسم فتُلتقط. مهام الاختبار واللنت (`testReleaseUnitTest` و`lintRelease`) لا تنتج حزمة
// موقّعة فلا تُرفض (المراجعة الثالثة ت11).
val releasePackagingTask =
    Regex("^(assemble|bundle|install|package|sign|validateSigning)Release(Bundle|UniversalApk)?$")
gradle.taskGraph.whenReady {
    val releaseTasks =
        allTasks.filter {
            it.path.startsWith("${project.path}:") && releasePackagingTask.matches(it.name)
        }
    if (releaseSigning == null && releaseTasks.isNotEmpty()) {
        if (!allowDebugSigning) {
            throw GradleException(
                "Release build refused: HASSALATI_SIGNING_PROPERTIES is not set " +
                    "(release tasks: ${releaseTasks.take(3).joinToString { it.name }}...). " +
                    "Debug signing is allowed only for size measurement / CI verification " +
                    "(HASSALATI_ALLOW_DEBUG_SIGNING=1). See app/README.md.",
            )
        }
        logger.warn(
            "WARNING: release build signed with the DEBUG key (HASSALATI_ALLOW_DEBUG_SIGNING=1). Do not distribute.",
        )
    }
}

// قفل تبعيات Gradle (TL-03): android/app/gradle.lockfile يُنشأ بـ
//   ./gradlew :app:dependencies --write-locks
// ويُلتزم، ويفحصه tool/check_architecture (أنماط maven في package-denylist.txt) وosv-scanner.
// يُقفل ما يُشحن ويُترجم فقط (*RuntimeClasspath و*CompileClasspath)، لا أدوات البناء
// مثل androidLintTool وunified-test-platform التي لا تدخل التطبيق (المراجعة الثالثة ج4).
configurations
    .matching { it.name.endsWith("RuntimeClasspath") || it.name.endsWith("CompileClasspath") }
    .configureEach { resolutionStrategy.activateDependencyLocking() }

android {
    namespace = "org.smartmoney.hassalati"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // معرّف مؤقت حتى يعتمد tech-lead المعرّف النهائي (لا يتغير بعد النشر).
        applicationId = "org.smartmoney.hassalati"
        // Android 8 (API 26) بقرار المؤسس 6 وADR-001 س13. صريح لا من flutter.minSdkVersion (24).
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (releaseSigning != null) {
            create("release") {
                storeFile = file(releaseSigning.getProperty("storeFile"))
                storePassword = releaseSigning.getProperty("storePassword")
                keyAlias = releaseSigning.getProperty("keyAlias")
                keyPassword = releaseSigning.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // R8 لتقليص الكود وتعتيمه، وتقليص الموارد (ADR-000 البند 1).
            // تعتيم Dart يتم بـ --obfuscate --split-debug-info في tool/build_android_release.sh.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            // دفاع ثانٍ: دون ملف توقيع ودون العلم لا يُعيَّن أي توقيع لـ release.
            signingConfig =
                when {
                    releaseSigning != null -> signingConfigs.getByName("release")
                    allowDebugSigning -> signingConfigs.getByName("debug")
                    else -> null
                }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
