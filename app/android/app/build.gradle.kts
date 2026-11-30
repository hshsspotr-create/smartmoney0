import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// توقيع الإصدار: ملف خصائص **خارج المستودع** يُحدَّد مساره بمتغير البيئة
// HASSALATI_SIGNING_PROPERTIES (TL-02). المفاتيح: storeFile وstorePassword
// وkeyAlias وkeyPassword. دون المتغير يُوقَّع بناء release بمفتاح debug،
// وهذا مقبول لقياس الحجم محلياً فقط، ولا يُرفع إلى المتجر.
val signingPropertiesPath: String? = System.getenv("HASSALATI_SIGNING_PROPERTIES")
val releaseSigning: Properties? =
    signingPropertiesPath?.let { path ->
        val file = file(path)
        require(file.isFile) { "HASSALATI_SIGNING_PROPERTIES does not point to a file" }
        Properties().apply { FileInputStream(file).use { load(it) } }
    }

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
            signingConfig =
                if (releaseSigning != null) {
                    signingConfigs.getByName("release")
                } else {
                    signingConfigs.getByName("debug")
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
