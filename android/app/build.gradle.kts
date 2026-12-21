plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keyProperties = java.util.Properties()
val keyPropertiesFile = listOf(
    file("key.properties"),
    rootProject.file("key.properties"),
).firstOrNull { it.exists() }
if (keyPropertiesFile != null) {
    keyPropertiesFile.inputStream().use { keyProperties.load(it) }
}

val releaseKeystorePath = System.getenv("KEYSTORE_PATH")?.takeIf { it.isNotBlank() }
    ?: keyProperties.getProperty("KEYSTORE_PATH")?.takeIf { it.isNotBlank() }
    ?: keyProperties.getProperty("storeFile")?.takeIf { it.isNotBlank() }
    ?: ""
val releaseKeystorePassword = System.getenv("KEYSTORE_PASSWORD")?.takeIf { it.isNotBlank() }
    ?: keyProperties.getProperty("KEYSTORE_PASSWORD")?.takeIf { it.isNotBlank() }
    ?: keyProperties.getProperty("storePassword")?.takeIf { it.isNotBlank() }
    ?: ""
val releaseKeyAlias = System.getenv("KEY_ALIAS")?.takeIf { it.isNotBlank() }
    ?: keyProperties.getProperty("KEY_ALIAS")?.takeIf { it.isNotBlank() }
    ?: keyProperties.getProperty("keyAlias")?.takeIf { it.isNotBlank() }
    ?: ""
val releaseKeyPassword = System.getenv("KEY_PASSWORD")?.takeIf { it.isNotBlank() }
    ?: keyProperties.getProperty("KEY_PASSWORD")?.takeIf { it.isNotBlank() }
    ?: keyProperties.getProperty("keyPassword")?.takeIf { it.isNotBlank() }
    ?: ""

val resolvedKeystoreFile = releaseKeystorePath
    .takeIf { it.isNotEmpty() }
    ?.let { path ->
        val f = file(path)
        if (f.exists()) f else rootProject.file(path)
    }

val hasReleaseSigning = resolvedKeystoreFile != null &&
    resolvedKeystoreFile.exists() &&
    releaseKeystorePassword.isNotEmpty() &&
    releaseKeyAlias.isNotEmpty() &&
    releaseKeyPassword.isNotEmpty()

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
        if (hasReleaseSigning) {
            create("release") {
                storeFile = resolvedKeystoreFile
                storePassword = releaseKeystorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            isMinifyEnabled = false
            isShrinkResources = false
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
