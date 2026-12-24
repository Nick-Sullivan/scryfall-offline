import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing: android/key.properties is written by CI from secrets (or
// created locally, gitignored). Absent -> debug signing so `flutter run
// --release` still works.
val keystoreProperties = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}
val hasReleaseKeystore = keystoreProperties.containsKey("storeFile")

android {
    namespace = "com.nicksullivan.scryfall_app"
    // Pinned to satisfy Google Play's Aug 2026 target-API requirement (API 36).
    // Overrides Flutter 3.32.8's default (35) so the level doesn't track Flutter.
    compileSdk = 36
    // Plugins (sqlite3_flutter_libs et al.) need NDK 27; Flutter's default
    // pin is older. NDK versions are backward compatible.
    ndkVersion = "27.0.12077973"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        applicationId = "com.nicksullivan.scryfall_app"
        // Play's automatic protection requires API 24+; Flutter 3.32.8's
        // default (21) would block it.
        minSdk = 24
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["appLabel"] = "Offline MTG Card Search"
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                storeFile = rootProject.file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

// A separate app, so a local build installs next to the Play one instead of
// failing on the signing key (or needing an uninstall that would delete the
// saved cards). Not an applicationIdSuffix: Flutter copies the "profile" build
// type into its plugins, which are libraries and can't have one.
androidComponents {
    onVariants { variant ->
        if (variant.buildType != "release") {
            variant.applicationId.set("com.nicksullivan.scryfall_app.dev")
            variant.manifestPlaceholders.put("appLabel", "Offline MTG Card Search (dev)")
        }
    }
}

flutter {
    source = "../.."
}
