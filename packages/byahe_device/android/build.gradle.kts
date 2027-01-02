group = "com.byahe365.device"
version = "1.0"

plugins {
    id("com.android.library")
}

android {
    namespace = "com.byahe365.device"
    compileSdk = 36

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    sourceSets {
        getByName("main") {
            java.srcDirs("src/main/kotlin")
        }
    }

    defaultConfig {
        minSdk = 24
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    // https://developer.android.com/google/play/integrity/setup
    implementation("com.google.android.play:integrity:1.7.0")
}
