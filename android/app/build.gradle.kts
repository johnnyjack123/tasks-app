plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "dev.todoapp.todo_app"
    // flutter_local_notifications compiles against 37, and the app must
    // not be below its plugins. Only the build sees this; minSdk and
    // targetSdk decide where the app runs.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications uses java.time, which Android
        // before 8 lacks.
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "dev.todoapp.todo_app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        // Releases are signed with the debug key the first ones were built
        // with, so each installs over the last: Android refuses an update
        // from another signer. CI gets that key file from a secret and names
        // it here, since where the Android Gradle plugin looks for its default
        // key differs between machines, and it quietly makes a new one there.
        System.getenv("TASKS_SIGNING_KEYSTORE")?.let { path ->
            create("shared") {
                storeFile = file(path)
                // The fixed, public credentials of every Android debug key.
                storePassword = "android"
                keyAlias = "androiddebugkey"
                keyPassword = "android"
            }
        }
    }

    buildTypes {
        release {
            signingConfig =
                signingConfigs.findByName("shared") ?: signingConfigs.getByName("debug")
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
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
    // Geofences and the current position for location reminders.
    implementation("com.google.android.gms:play-services-location:21.3.0")
    // FileProvider, to open attachments in other apps.
    implementation("androidx.core:core:1.19.0")
    // Background sync while the app is closed (BackgroundSync.kt).
    implementation("androidx.work:work-runtime:2.11.2")
}
