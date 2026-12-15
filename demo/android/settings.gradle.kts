// The Android demo shell. It builds bridgekit from this checkout
// (includeBuild below), so the app always runs the code next to it.
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
plugins {
    id("org.gradle.toolchains.foojay-resolver-convention") version "1.0.0"
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}

rootProject.name = "bridgekit-demo"
include(":app")

// Substitutes ../../android's :bridgekit and :bridgekit-stripe for
// com.github.xkraty:bridgekit and com.github.xkraty:bridgekit-stripe.
includeBuild("../../android")
