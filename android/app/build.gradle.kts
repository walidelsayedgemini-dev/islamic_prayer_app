plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val storeReleaseRequested =
    providers.gradleProperty("firdawsStoreRelease").orNull == "true" ||
        System.getenv("FIRDAWS_STORE_RELEASE") == "true"
val storeKeystorePath = System.getenv("FIRDAWS_ANDROID_KEYSTORE_PATH")
val storeKeystorePassword = System.getenv("FIRDAWS_ANDROID_STORE_PASSWORD")
val storeKeyAlias = System.getenv("FIRDAWS_ANDROID_KEY_ALIAS")
val storeKeyPassword = System.getenv("FIRDAWS_ANDROID_KEY_PASSWORD")
if (storeReleaseRequested) {
    val missing = listOf(
        "FIRDAWS_ANDROID_KEYSTORE_PATH" to storeKeystorePath,
        "FIRDAWS_ANDROID_STORE_PASSWORD" to storeKeystorePassword,
        "FIRDAWS_ANDROID_KEY_ALIAS" to storeKeyAlias,
        "FIRDAWS_ANDROID_KEY_PASSWORD" to storeKeyPassword,
    ).filter { it.second.isNullOrBlank() }.map { it.first }
    if (missing.isNotEmpty()) {
        throw GradleException(
            "Store signing requested but missing: ${missing.joinToString()}",
        )
    }
    if (!file(storeKeystorePath!!).isFile) {
        throw GradleException("Configured Android keystore file does not exist.")
    }
}

android {
    namespace = "com.islamic.app.islamic_prayer_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.islamic.app.islamic_prayer_app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        multiDexEnabled = true
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (storeReleaseRequested) {
            create("firdawsStoreRelease") {
                storeFile = file(storeKeystorePath!!)
                storePassword = storeKeystorePassword!!
                keyAlias = storeKeyAlias!!
                keyPassword = storeKeyPassword!!
            }
        }
    }

    buildTypes {
        release {
            // Default CI artifact remains debug-key signed and explicitly is not
            // a store release. Store mode fails closed unless protected secrets
            // provide a real upload key and alias.
            signingConfig = if (storeReleaseRequested) {
                signingConfigs.getByName("firdawsStoreRelease")
            } else {
                signingConfigs.getByName("debug")
            }
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
