import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Three apps share this project. Flutter passes the entry point, for example
// `flutter build apk -t lib/main_kitchen.dart`, and that decides which app it is.
val entryPoint = (findProperty("target") as String?).orEmpty()
val staffApp = when {
    entryPoint.endsWith("main_partner.dart") -> "rider" to "TIFBOX Rider"
    entryPoint.endsWith("main_kitchen.dart") -> "kitchen" to "TIFBOX Kitchen"
    else -> null
}

val releaseKey = Properties().apply { rootProject.file("key.properties").takeIf { it.exists() }?.inputStream()?.use { load(it) } }

android {
    namespace = "com.tifboxmeals.tifbox"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.tifboxmeals.tifbox" + (staffApp?.let { "." + it.first } ?: "")
        manifestPlaceholders["appLabel"] = staffApp?.second ?: "TIFBOX"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // The keystore library for the sign-in needs Android 7.
        minSdk = maxOf(24, flutter.minSdkVersion)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // The rider and kitchen apps do not open customer links or ask for a location.
    if (staffApp != null) sourceSets["main"].manifest.srcFile("src/staff/AndroidManifest.xml")

    if (!releaseKey.isEmpty) signingConfigs.create("release") {
        storeFile = rootProject.file(releaseKey.getProperty("storeFile"))
        storePassword = releaseKey.getProperty("storePassword")
        keyAlias = releaseKey.getProperty("keyAlias")
        keyPassword = releaseKey.getProperty("keyPassword")
    }

    buildTypes {
        // Unencrypted connections: only to a test server, and never in a released app.
        all { manifestPlaceholders["cleartext"] = if (name == "release") "false" else "true" }
        release {
            // Your own key: put storeFile, storePassword, keyAlias and keyPassword in android/key.properties (see README.md).
            // Without that file the test key is used. Such an app is for trying out only: anybody can sign a changed copy of it.
            signingConfig = signingConfigs.getByName(if (releaseKey.isEmpty) "debug" else "release")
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
