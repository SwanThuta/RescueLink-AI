plugins {
    id("com.android.application") version "8.13.2"
    id("org.jetbrains.kotlin.android") version "2.2.21"
}

android {
    namespace = "org.rescuelink.demo"
    compileSdk = 36

    defaultConfig {
        applicationId = "org.rescuelink.demo"
        minSdk = 26
        targetSdk = 35
        versionCode = 1
        versionName = "0.1-demo"
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

kotlin {
    compilerOptions.jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
}
