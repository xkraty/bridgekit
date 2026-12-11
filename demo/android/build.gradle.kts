plugins {
    // The same Android Gradle Plugin as the library (../../android/gradle/libs.versions.toml).
    id("com.android.application") version "9.4.0" apply false
    // Only applied when app/google-services.json exists (push on Android).
    id("com.google.gms.google-services") version "4.4.4" apply false
}
