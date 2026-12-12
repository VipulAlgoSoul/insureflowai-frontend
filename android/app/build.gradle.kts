plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.insureflowai.insureflowai"
    // 36, not flutter.compileSdkVersion (35 on Flutter 3.29):
    // flutter_secure_storage warns it requires 36 or higher.
    compileSdk = 36
    // Pinned to the highest version any plugin asks for (flutter_secure_storage,
    // path_provider_android, permission_handler_android and
    // shared_preferences_android all want 27.0.12077973) rather than
    // flutter.ndkVersion's 26.3.x. NDK releases are backward compatible, so
    // the highest wins.
    ndkVersion = "27.0.12077973"

    // 17 to match what permission_handler_android 14.x compiles against.
    // Mixing JVM targets across modules fails the Kotlin/Java consistency
    // check, so the app has to move up with the plugins.
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.insureflowai.app"
        // 23 (Android 6.0), not flutter.minSdkVersion: flutter_secure_storage
        // needs 23 for the Keystore-backed EncryptedSharedPreferences it keeps
        // the JWTs in. 23 is also where runtime permissions begin, which is the
        // model lib/core/permissions/app_permissions.dart is written against.
        minSdk = 23
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

flutter {
    source = "../.."
}

// Google sign-in: the Firebase config (Firebase console -> Project settings ->
// the com.insureflowai.app Android app). Without it the app still builds and
// the "Continue with Google" button stays hidden.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}
