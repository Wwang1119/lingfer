import java.util.Base64

plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

val hasLingferDevChannel: Boolean = (project.findProperty("dart-defines") as? String)
    ?.split(",")
    ?.any { token ->
        runCatching {
            String(Base64.getDecoder().decode(token)) == "LINGFER_DEV_CHANNEL=true"
        }.getOrDefault(false)
    } ?: false

android {
    namespace = "com.wang.lingfer"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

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
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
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
    // Apache-2.0 PDF text extraction for academic papers on Android
    implementation("com.tom-roush:pdfbox-android:2.0.27.0")
}

flutter {
    source = "../.."
}
