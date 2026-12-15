group = "dev.todoapp.engine_channels"
version = "1.0"

// The Android Gradle plugin comes from the app (android/settings.gradle.kts).
plugins {
    id("com.android.library")
}

android {
    namespace = "dev.todoapp.engine_channels"
    compileSdk = 37

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        minSdk = 24
    }
}
