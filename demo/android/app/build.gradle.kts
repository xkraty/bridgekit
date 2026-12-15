import java.util.Properties

plugins {
    id("com.android.application")
}

// demo/android/local.properties: the server's address, the Google client id.
val local = Properties().apply {
    rootProject.file("local.properties").takeIf { it.exists() }?.inputStream()?.use(::load)
}
val demoUrl = local.getProperty("bridgekit.demo.url")?.trim()?.trimEnd('/') ?: "http://10.0.2.2:3000"
val googleServerClientId = local.getProperty("google.server.client.id")?.trim().orEmpty()
// push: FCM only when the Firebase project's file is there.
val firebase = file("google-services.json").exists()
if (firebase) apply(plugin = "com.google.gms.google-services")

android {
    namespace = "dev.bridgekit.demo"
    compileSdk = 37 // Stripe paymentsheet 24.2 needs 37

    defaultConfig {
        applicationId = "dev.bridgekit.demo"
        minSdk = 28
        targetSdk = 36
        versionCode = 1
        versionName = "1.0"
        buildConfigField("String", "DEMO_URL", "\"$demoUrl\"")
        // sign-in reads this string when SignInComponent.googleServerClientId isn't set.
        resValue("string", "bridgekit_google_client_id", googleServerClientId)
    }

    buildFeatures {
        buildConfig = true
        resValues = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

dependencies {
    // Any version: the includeBuild in settings.gradle.kts substitutes the checkout.
    implementation("com.github.xkraty:bridgekit:" + rootProject.file("../../VERSION").readText().trim())
    implementation("com.github.xkraty:bridgekit-stripe:" + rootProject.file("../../VERSION").readText().trim())
    implementation("com.google.android.material:material:1.12.0")
    implementation("androidx.appcompat:appcompat:1.7.0")
    if (firebase) implementation("com.google.firebase:firebase-messaging:24.1.0")
}
