plugins {
    alias(libs.plugins.android.library)
    alias(libs.plugins.kotlin.serialization)
    alias(libs.plugins.kotlin.compose)
    `maven-publish`
}

// JitPack's coordinates for github.com/xkraty/bridgekit, so an app's
// includeBuild substitutes this project for the published artifact.
group = "com.github.xkraty"
version = rootProject.file("../VERSION").readText().trim()

android {
    namespace = "dev.bridgekit"
    compileSdk = 36

    defaultConfig {
        minSdk = 28
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        compose = true
    }

    testOptions {
        // android.util.Log is a stub on the JVM; let it return defaults.
        unitTests.isReturnDefaultValues = true
    }

    publishing {
        singleVariant("release") {
            withSourcesJar()
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

dependencies {
    // In the public API: the components extend these types.
    api(libs.hotwire.core)
    api(libs.hotwire.navigation.fragments)
    implementation(libs.androidx.appcompat)
    implementation(libs.material)
    implementation(libs.kotlinx.serialization.json)
    implementation(libs.play.review)
    implementation(libs.androidx.biometric)
    implementation(libs.androidx.lifecycle.process)
    // "push" reads the FCM token when the app has Firebase; it isn't shipped.
    compileOnly(libs.firebase.messaging)
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.compose.material3)

    testImplementation(libs.junit)
}

publishing {
    publications {
        register<MavenPublication>("release") {
            artifactId = "bridgekit"
            afterEvaluate { from(components["release"]) }
        }
    }
}
