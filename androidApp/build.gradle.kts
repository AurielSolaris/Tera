import java.util.Properties

plugins {
    id("com.android.application")
    kotlin("plugin.compose")
}

val localProperties = Properties().apply {
    rootProject.file("local.properties").takeIf { it.isFile }?.inputStream()?.use { load(it) }
}
val signingPropertiesFile = providers.gradleProperty("teraSigningProperties").orNull
    ?.let { rootProject.file(it) }
    ?: localProperties.getProperty("tera.signingProperties")?.let { rootProject.file(it) }

android {
    namespace = "tera.android"
    compileSdk = 36

    defaultConfig {
        applicationId = "app.auriel.tera.compose"
        minSdk = 31
        targetSdk = 36
        versionCode = 1
        versionName = "0.1.0-beta"
    }

    if (signingPropertiesFile != null) {
        require(signingPropertiesFile.isFile) { "Tera signing properties file is unavailable." }
        val credentials = Properties().apply { signingPropertiesFile.inputStream().use { load(it) } }
        fun credential(name: String): String =
            requireNotNull(credentials.getProperty(name)?.takeIf { it.isNotBlank() }) {
                "Tera signing properties are missing $name."
            }

        val releaseSigning = signingConfigs.create("teraRelease") {
            storeFile = signingPropertiesFile.parentFile.resolve(credential("storeFile"))
            storePassword = credential("storePassword")
            keyAlias = credential("keyAlias")
            keyPassword = credential("keyPassword")
        }
        buildTypes.named("release") { signingConfig = releaseSigning }
    }

    buildTypes.named("release") {
        isMinifyEnabled = true
        isShrinkResources = true
        proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
    }

    buildFeatures {
        compose = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

dependencies {
    implementation("androidx.activity:activity-compose:1.12.4")
    implementation("com.google.code.gson:gson:2.13.1")
    implementation("androidx.compose.material:material:1.9.3")
}
