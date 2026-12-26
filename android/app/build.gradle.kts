import java.util.Base64

plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

// Read only the non-sensitive native build flags. Credential values never
// become Android resources, Gradle properties or manifest placeholders.
val nativeFlags = (project.findProperty("dart-defines") as? String)
    ?.split(",")
    ?.mapNotNull { token ->
        val value = runCatching { String(Base64.getDecoder().decode(token)) }.getOrNull()
            ?: return@mapNotNull null
        val key = value.substringBefore('=')
        if (key in setOf("LINGFER_DEV_CHANNEL", "LINGFER_GIT_SHA", "LINGFER_INTERNAL_BUILD", "LINGFER_LATIN_OCR_ONLY")) {
            key to value.substringAfter('=', "")
        } else null
    }?.toMap().orEmpty()
val hasLingferDevChannel = nativeFlags["LINGFER_DEV_CHANNEL"] == "true"
val latinOnly = nativeFlags["LINGFER_LATIN_OCR_ONLY"] == "true"
val buildCommit = nativeFlags["LINGFER_GIT_SHA"]?.takeIf { it.matches(Regex("[a-f0-9]{7,40}")) } ?: "unknown"

// An unsigned local check is safe without a keystore. Never silently sign a
// production artifact with the SDK's debug key.
val signingEnvironment = listOf("KEYSTORE", "STORE_PASSWORD", "KEY_ALIAS", "KEY_PASSWORD")
    .associateWith { System.getenv("LINGFER_ANDROID_$it")?.takeIf(String::isNotBlank) }
val hasSigningKey = signingEnvironment.values.all { it != null }
val legacyCandidate = project.findProperty("lingferLegacyCandidate") == "true"
require(!legacyCandidate || nativeFlags["LINGFER_INTERNAL_BUILD"] == "true") {
    "Legacy debug signing requires an explicit internal candidate build."
}
require(hasSigningKey || signingEnvironment.values.all { it == null }) {
    "Incomplete Android release signing configuration."
}

android {
    namespace = "com.wang.lingfer"
    buildFeatures { buildConfig = true }
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    // A smaller build can omit both script-specific models and their APIs.
    sourceSets.getByName("main").java.srcDir(
        if (latinOnly) "src/ocrLatin/kotlin" else "src/ocrMulti/kotlin"
    )

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.wang.lingfer"
        minSdk = maxOf(23, flutter.minSdkVersion)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        resValue("bool", "lingfer_dev_channel", hasLingferDevChannel.toString())
        manifestPlaceholders["lingferBuildId"] = "git-$buildCommit-dev-$hasLingferDevChannel"
    }

    signingConfigs {
        if (hasSigningKey) {
            create("lingferRelease") {
                storeFile = file(signingEnvironment.getValue("KEYSTORE")!!)
                storePassword = signingEnvironment.getValue("STORE_PASSWORD")
                keyAlias = signingEnvironment.getValue("KEY_ALIAS")
                keyPassword = signingEnvironment.getValue("KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            // Flutter adds 2000 to the version code of a split arm64 APK.
            // A single internal ABI keeps the exact build number used by iOS.
            if (nativeFlags["LINGFER_INTERNAL_BUILD"] == "true" &&
                project.findProperty("target-platform") == "android-arm64" &&
                project.findProperty("split-per-abi") != "true"
            ) {
                ndk.abiFilters.clear()
                ndk.abiFilters.add("arm64-v8a")
            }
            signingConfig = when {
                legacyCandidate -> signingConfigs.getByName("debug")
                hasSigningKey -> signingConfigs.getByName("lingferRelease")
                else -> null
            }
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

dependencies {
    // Bundled offline English OCR model (zero runtime download required)
    implementation("com.google.mlkit:text-recognition:16.0.1")
    if (!latinOnly) {
        implementation("com.google.mlkit:text-recognition-chinese:16.0.1")
        implementation("com.google.mlkit:text-recognition-japanese:16.0.1")
    }
    // Apache-2.0 PDF text extraction for academic papers on Android
    implementation("com.tom-roush:pdfbox-android:2.0.27.0")
}

flutter {
    source = "../.."
}
