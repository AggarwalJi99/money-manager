import java.util.Properties
plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keyProperties = Properties()
val appKeyProps = file("key.properties")
val rootKeyProps = rootProject.file("key.properties")
if (appKeyProps.exists()) {
    val stream = appKeyProps.inputStream()
    try {
        keyProperties.load(stream)
    } finally {
        stream.close()
    }
} else if (rootKeyProps.exists()) {
    val stream = rootKeyProps.inputStream()
    try {
        keyProperties.load(stream)
    } finally {
        stream.close()
    }
}

fun readSigningValue(
    props: java.util.Properties,
    envName: String,
    propKey1: String,
    propKey2: String,
): String {
    val envVal: String? = System.getenv(envName)
    if (envVal != null && envVal.isNotBlank()) return envVal.trim()

    val prop1: String? = props.getProperty(propKey1)
    if (prop1 != null && prop1.isNotBlank()) return prop1.trim()

    val prop2: String? = props.getProperty(propKey2)
    if (prop2 != null && prop2.isNotBlank()) return prop2.trim()

    return ""
}

val releaseKeystorePath: String = readSigningValue(keyProperties, "KEYSTORE_PATH", "KEYSTORE_PATH", "storeFile")
val releaseKeystorePassword: String = readSigningValue(keyProperties, "KEYSTORE_PASSWORD", "KEYSTORE_PASSWORD", "storePassword")
val releaseKeyAlias: String = readSigningValue(keyProperties, "KEY_ALIAS", "KEY_ALIAS", "keyAlias")
val releaseKeyPassword: String = readSigningValue(keyProperties, "KEY_PASSWORD", "KEY_PASSWORD", "keyPassword")

val resolvedKeystoreFile: java.io.File? = if (releaseKeystorePath.isNotEmpty()) {
    val f1: java.io.File = file(releaseKeystorePath)
    if (f1.exists()) {
        f1
    } else {
        val f2: java.io.File = rootProject.file(releaseKeystorePath)
        if (f2.exists()) f2 else null
    }
} else {
    null
}

val hasReleaseSigning: Boolean =
    resolvedKeystoreFile != null &&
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
            val ksFile: java.io.File = resolvedKeystoreFile!!
            create("release") {
                storeFile = ksFile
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
