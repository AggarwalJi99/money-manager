plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.money_manager"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // FinTrack application ID — kept stable so APKs update in place.
        applicationId = "com.example.money_manager"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            val kp = System.getenv("KEYSTORE_PATH")
                ?: file("key.properties").readProperties()["KEYSTORE_PATH"]?.toString()
                ?: ""
            val ksPwd = System.getenv("KEYSTORE_PASSWORD")
                ?: file("key.properties").readProperties()["KEYSTORE_PASSWORD"]?.toString()
                ?: ""
            val kAlias = System.getenv("KEY_ALIAS")
                ?: file("key.properties").readProperties()["KEY_ALIAS"]?.toString()
                ?: ""
            val kPwd = System.getenv("KEY_PASSWORD")
                ?: file("key.properties").readProperties()["KEY_PASSWORD"]?.toString()
                ?: ""

            if (kp.isNotEmpty() && ksPwd.isNotEmpty() && kAlias.isNotEmpty() && kPwd.isNotEmpty()) {
                storeFile = file(kp)
                storePassword = ksPwd
                this["keyAlias"] = kAlias
                this["keyPassword"] = kPwd
            } else {
                // Fall back to debug signing for local dev builds when no release vars are present.
                storeFile = file("${rootProject.projectDir}/debug.keystore")
                storePassword = "android"
                this["keyAlias"] = "androiddebugkey"
                this["keyPassword"] = "android"
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.named("release")
            minifyEnabled = false
            shrinkResources = false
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
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}