import java.io.File
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing reads the keystore and its passwords from outside the repo,
// so nothing secret is committed. Without them the build falls back to debug keys.
val sadaKeyProps = Properties().apply {
    val f = File(System.getenv("SADA_KEY_PROPS") ?: "/workspace/keys/passwords.txt")
    if (f.exists()) f.inputStream().use { load(it) }
}
val sadaKeystore = File(System.getenv("SADA_KEYSTORE") ?: "/workspace/keys/sada-release.jks")
val hasSadaKeystore = sadaKeystore.exists() && sadaKeyProps.getProperty("store") != null

android {
    namespace = "com.elnagarsmart.sada"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // flutter_local_notifications needs the newer java.time APIs on old devices.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.elnagarsmart.sada"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasSadaKeystore) {
            create("release") {
                storeFile = sadaKeystore
                storePassword = sadaKeyProps.getProperty("store")
                keyAlias = sadaKeyProps.getProperty("alias")
                keyPassword = sadaKeyProps.getProperty("key")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasSadaKeystore) {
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
