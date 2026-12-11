import java.util.Properties

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing comes from android/key.properties (on a computer) or from
// KEYSTORE_* environment variables (the GitHub release build). With neither,
// release builds use the debug key, so `flutter run --release` still works.
// Both files and variables stay out of git (see .gitignore).
val keystoreProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}

fun signingValue(property: String, environment: String): String? =
    keystoreProperties.getProperty(property)
        ?: System.getenv(environment)?.takeIf { it.isNotBlank() }

val releaseStoreFile = signingValue("storeFile", "KEYSTORE_PATH")

android {
    namespace = "com.example.expense_tracker"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.expense_tracker"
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
        manifestPlaceholders["appLabel"] = "KeepTang"
    }

    signingConfigs {
        if (releaseStoreFile != null) {
            create("release") {
                storeFile = file(releaseStoreFile)
                storePassword = signingValue("storePassword", "KEYSTORE_PASSWORD")
                keyAlias = signingValue("keyAlias", "KEY_ALIAS")
                keyPassword = signingValue("keyPassword", "KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        // KEEPTANG_SIDE_BY_SIDE=1 builds a debug app that installs next to the
        // released one (".debug", "KeepTang Debug") instead of replacing it,
        // since a debug build cannot update a release-signed install without
        // wiping its data. Needs android/app/src/debug/google-services.json
        // with a client for the ".debug" package (not in git).
        if (System.getenv("KEEPTANG_SIDE_BY_SIDE") == "1") {
            getByName("debug") {
                applicationIdSuffix = ".debug"
                manifestPlaceholders["appLabel"] = "KeepTang Debug"
            }
        }
        release {
            signingConfig = signingConfigs.getByName(
                if (releaseStoreFile != null) "release" else "debug",
            )
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

// The slip QR reader (google_mlkit_barcode_scanning) bundles its model for
// every CPU type (+15 MB). The Google Play services build has the same API
// and downloads the model once on the phone instead; until then QR codes are
// simply not read and the slip is read from its text as before.
configurations.all {
    exclude(group = "com.google.mlkit", module = "barcode-scanning")
}

dependencies {
    implementation("com.google.android.gms:play-services-mlkit-barcode-scanning:18.3.1")
    implementation("cz.adaptech.tesseract4android:tesseract4android:4.9.0")
    // FileProvider, for handing downloaded update APKs to the installer.
    implementation("androidx.core:core:1.13.1")
}

flutter {
    source = "../.."
}
