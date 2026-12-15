// The Android half of bridgekit: the library module :bridgekit, and
// :bridgekit-stripe, Stripe's payment sheet and Connect onboarding, apart so
// that only apps that take payments bring Stripe's SDK.
//
// An app uses it from a git tag through JitPack, or from a checkout with
// includeBuild("<path to bridgekit>/android") in its settings.gradle.kts:
// Gradle then substitutes this project for the JitPack coordinates.
pluginManagement {
    repositories {
        google {
            content {
                includeGroupByRegex("com\\.android.*")
                includeGroupByRegex("com\\.google.*")
                includeGroupByRegex("androidx.*")
            }
        }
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

rootProject.name = "bridgekit-android"
include(":bridgekit")
include(":bridgekit-stripe")
