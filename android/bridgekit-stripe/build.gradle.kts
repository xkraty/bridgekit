plugins {
    alias(libs.plugins.android.library)
    alias(libs.plugins.kotlin.serialization)
    `maven-publish`
}

// Stripe's payment sheet and Connect onboarding for bridgekit, apart from
// :bridgekit so that only apps that take payments bring Stripe's SDK. The
// same JitPack coordinates' group as :bridgekit, artifact bridgekit-stripe.
group = "com.github.xkraty"
version = rootProject.file("../VERSION").readText().trim()

android {
    namespace = "dev.bridgekit.stripe"
    compileSdk = 37 // Stripe 24.2 (paymentsheet, connect) needs 37

    defaultConfig {
        minSdk = 28
        consumerProguardFiles("consumer-rules.pro")
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    testOptions {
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
    api(project(":bridgekit"))
    implementation(libs.androidx.appcompat)
    implementation(libs.androidx.fragment)
    implementation(libs.kotlinx.serialization.json)
    implementation(libs.kotlinx.coroutines.android)
    implementation(libs.stripe.paymentsheet)
    implementation(libs.stripe.connect)

    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)
}

publishing {
    publications {
        register<MavenPublication>("release") {
            artifactId = "bridgekit-stripe"
            afterEvaluate { from(components["release"]) }
        }
    }
}
