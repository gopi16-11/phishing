plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.phishing_detector"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_1_8
        targetCompatibility = JavaVersion.VERSION_1_8
    }

    kotlinOptions {
        jvmTarget = "1.8"
    }

    defaultConfig {
        applicationId = "com.example.phishing_detector"
        minSdk = 23 
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        getByName("release") {
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.3")
}

// --- PERMANENT FIX FOR 'telephony' NAMESPACE ERROR ---
// Instead of afterEvaluate, we apply the namespace directly 
// to all subprojects that don't have one.
subprojects {
    val subproject = this
    if (subproject.name == "telephony") {
        project.plugins.withType(com.android.build.gradle.api.AndroidBasePlugin::class.java) {
            val android = subproject.extensions.getByName("android") as com.android.build.gradle.BaseExtension
            android.namespace = "com.shounakmulay.telephony"
        }
    }
}