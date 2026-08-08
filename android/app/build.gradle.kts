import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing. Absent key.properties (a fresh clone), release builds fall
// back to the debug key rather than failing outright.
val keystoreProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}
val hasReleaseKey = keystoreProperties.containsKey("storeFile")

android {
    namespace = "app.auriel.tera"
    // file_picker's flutter_plugin_android_lifecycle requires compiling
    // against API 36; the Flutter default is still 34. targetSdk stays on the
    // Flutter default so runtime behavior is unchanged.
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications uses java.time; desugaring is required.
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // Renamed in 0.4.0 from app.tera.auriel, so it matches the rest of
        // the family.
        //
        // Android identifies an installed app by this string and nothing
        // else, and there is no supported way to change it in place: no
        // manifest entry, no upgrade path, no flag. A 0.4.0 install therefore
        // sits BESIDE an older Tera rather than replacing it, with its own
        // data directory and no access to the old one's.
        //
        // The migration is a .trbz: export from the old app, import into the
        // new one, then uninstall the old. This is called out in the release
        // notes and the README rather than left for someone to discover.
        applicationId = "app.auriel.tera"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // Android 12 and up, matching the rest of the family.
        minSdk = 31
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                storeFile = rootProject.file(
                    keystoreProperties["storeFile"] as String
                )
                storePassword = keystoreProperties["storePassword"] as String
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
            }
        }
    }

    buildTypes {
        release {
            // Falls back to the debug key on a fresh clone, where key.properties
            // is absent, so `flutter run --release` still works there.
            signingConfig = if (hasReleaseKey) {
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}
