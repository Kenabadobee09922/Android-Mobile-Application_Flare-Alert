plugins {
    id("com.android.application")
    id("com.google.gms.google-services")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.flare_new"
    compileSdk = 36
    ndkVersion = "27.0.12077973"

    compileOptions {
        // --- CHANGED TO JAVA 17 TO FIX WARNINGS ---
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        // --- CHANGED TO JAVA 17 ---
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.example.flare_new"
        minSdk = flutter.minSdkVersion
        targetSdk = 34
        versionCode = 1
        versionName = "1.0"
        multiDexEnabled = true
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation("androidx.multidex:multidex:2.0.1")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.4")

    // --- IMPORTANT: KEEPS APP WORKING ON SDK 35 ---
    constraints {
        implementation("androidx.browser:browser:1.8.0") {
            because("androidx.browser:1.9.0 requires Android SDK 36")
        }
    }
}

// --- DOUBLE CHECK: FORCE STRATEGY ---
configurations.all {
    resolutionStrategy {
        force("androidx.browser:browser:1.8.0")
    }
}
