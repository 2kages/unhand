plugins {
    alias(libs.plugins.android)
    alias(libs.plugins.kotlin)
    alias(libs.plugins.compose)
}

android {
    namespace = "com.twokages.phoneconnector"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.twokages.phoneconnector"
        minSdk = 30
        targetSdk = 35
        versionCode = 1
        versionName = "1.0"
        for (name in listOf("relay", "source")) buildConfigField("String", name.uppercase(), "\"${property(name)}\"")
    }

    // The key is given from outside: -Pkeystore=… and the environment variable ORG_GRADLE_PROJECT_keystorePassword
    val keystore = findProperty("keystore") as String?
    if (keystore != null) signingConfigs.create("release") {
        storeFile = file(keystore)
        storePassword = property("keystorePassword") as String
        keyAlias = "phoneconnector"
        keyPassword = storePassword
    }
    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
            signingConfig = signingConfigs.findByName("release")
        }
    }
    buildFeatures {
        compose = true
        buildConfig = true
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlin { compilerOptions { jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17 } }
}

dependencies {
    implementation(platform(libs.compose.bom))
    implementation(libs.material3)
    implementation(libs.activity.compose)
    implementation(libs.coroutines)
    implementation(libs.okhttp)

    testImplementation(libs.junit)
    testImplementation(libs.coroutines.test)
    testImplementation(libs.mockwebserver)
    testImplementation(libs.json)
}
