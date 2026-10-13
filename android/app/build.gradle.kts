// SPDX-License-Identifier: GPL-3.0-or-later

import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Application identity lives in android/gradle.properties so it can be
// replaced in one place; it becomes immutable once published (ADR-0012).
val appId: String = providers.gradleProperty("neartalk.applicationId").get()
val appIdProvisional: Boolean =
    providers.gradleProperty("neartalk.applicationIdProvisional").get().toBoolean()

// Release signing comes from android/key.properties (git-ignored) or from
// NEARTALK_* environment variables, never from the repository (RULES.md §9).
val keyProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}
fun signingValue(key: String, env: String): String? =
    keyProperties.getProperty(key) ?: System.getenv(env)
val releaseStoreFile: String? = signingValue("storeFile", "NEARTALK_KEYSTORE_PATH")
val hasReleaseKey = releaseStoreFile != null

android {
    // Internal code namespace, not the published identity (ADR-0012).
    namespace = "org.neartalk.neartalk"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = appId
        // Android 10 baseline (DP-009, ADR-0010).
        minSdk = 29
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    externalNativeBuild {
        cmake {
            path = file("src/main/cpp/CMakeLists.txt")
            version = "3.22.1"
        }
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                storeFile = file(releaseStoreFile!!)
                storePassword = signingValue("storePassword", "NEARTALK_KEYSTORE_PASSWORD")
                keyAlias = signingValue("keyAlias", "NEARTALK_KEY_ALIAS")
                keyPassword = signingValue("keyPassword", "NEARTALK_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            // Without a release key, release builds are debug-signed: fine for
            // profiling on devices, never publishable (docs/release.md §4).
            signingConfig = signingConfigs.getByName(if (hasReleaseKey) "release" else "debug")
        }
    }

    // F-Droid rejects the Google-encrypted dependency metadata block (ADR-0012).
    dependenciesInfo {
        includeInApk = false
        includeInBundle = false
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

// A release signed for publication must not carry a provisional applicationId
// (DP-002, blocker of F1.9).
val checkPublishableIdentity by tasks.registering {
    val provisional = appIdProvisional
    val publishable = hasReleaseKey
    val id = appId
    doLast {
        if (provisional && publishable) {
            throw GradleException(
                "applicationId '$id' is provisional (DP-002). Set a project-controlled " +
                    "neartalk.applicationId and neartalk.applicationIdProvisional=false in " +
                    "android/gradle.properties before building a publishable release.",
            )
        }
    }
}
tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    dependsOn(checkPublishableIdentity)
}
