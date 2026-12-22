import java.io.File
import java.io.FileInputStream
import java.util.Properties
import org.gradle.api.GradleException

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val isReleaseBuildRequested = gradle.startParameter.taskNames.any {
    it.contains("release", ignoreCase = true)
}

if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
} else if (isReleaseBuildRequested) {
    throw GradleException(
        "Missing release signing configuration: expected android/key.properties."
    )
}

android {
    namespace = "com.mrhrafi3.sonora"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.mrhrafi3.sonora"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        resourceConfigurations += listOf("en")
    }

    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                val storeFilePath = keystoreProperties.getProperty("storeFile")?.trim().orEmpty()
                val storePasswordValue = keystoreProperties.getProperty("storePassword")?.trim().orEmpty()
                val keyAliasValue = keystoreProperties.getProperty("keyAlias")?.trim().orEmpty()
                val keyPasswordValue = keystoreProperties.getProperty("keyPassword")?.trim().orEmpty()

                if (isReleaseBuildRequested) {
                    val missingKeys = buildList {
                        if (storeFilePath.isEmpty()) add("storeFile")
                        if (storePasswordValue.isEmpty()) add("storePassword")
                        if (keyAliasValue.isEmpty()) add("keyAlias")
                        if (keyPasswordValue.isEmpty()) add("keyPassword")
                    }
                    if (missingKeys.isNotEmpty()) {
                        throw GradleException(
                            "Incomplete release signing configuration in android/key.properties: " +
                                "missing ${missingKeys.joinToString(", ")}."
                        )
                    }
                }

                if (storeFilePath.isNotEmpty()) {
                    val userHome = System.getProperty("user.home")
                    val resolvedStoreFile = when {
                        storeFilePath.startsWith("~/") -> File(userHome, storeFilePath.removePrefix("~/"))
                        storeFilePath.startsWith("\$HOME/") -> File(userHome, storeFilePath.removePrefix("\$HOME/"))
                        else -> file(storeFilePath)
                    }
                    if (isReleaseBuildRequested && !resolvedStoreFile.exists()) {
                        throw GradleException(
                            "Release keystore not found at ${resolvedStoreFile.path}."
                        )
                    }
                    storeFile = resolvedStoreFile
                }

                storePassword = storePasswordValue
                keyAlias = keyAliasValue
                keyPassword = keyPasswordValue
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }

    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
        resources {
            excludes += setOf(
                "META-INF/*.version",
                "META-INF/version-control-info.textproto",
                "META-INF/*.kotlin_module",
                "META-INF/CHANGES",
                "META-INF/README.md",
                "DebugProbesKt.bin",
                "kotlin/**",
            )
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
