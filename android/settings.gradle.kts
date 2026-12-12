pluginManagement {
    val flutterSdkPath = run {
        val properties = java.util.Properties()
        file("local.properties").inputStream().use { properties.load(it) }
        val flutterSdkPath = properties.getProperty("flutter.sdk")
        require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
        flutterSdkPath
    }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "8.7.3" apply false
    // 2.1.0, not the Flutter 3.29 template's 1.8.22: permission_handler_android
    // 14.x declares its JVM target through the `kotlin { compilerOptions { } }`
    // DSL, which only exists in the Kotlin Gradle Plugin 2.0+. On 1.8.22 the
    // plugin's own build script fails to compile before anything is built.
    id("org.jetbrains.kotlin.android") version "2.1.0" apply false
    // Google sign-in (Firebase): reads app/google-services.json. Applied in
    // app/build.gradle.kts only when that file is present.
    id("com.google.gms.google-services") version "4.4.2" apply false
}

include(":app")
