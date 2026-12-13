import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

val localConfig = Properties().apply {
    val file = rootProject.file("local.properties")
    if (file.exists()) file.inputStream().use(::load)
}

android {
    namespace = "sh.dreamcloud.exit"
    compileSdk = 36

    defaultConfig {
        applicationId = "sh.dreamcloud.exit"
        minSdk = 29
        targetSdk = 36
        versionCode = 1
        versionName = "0.1"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
    buildFeatures { compose = true }
    buildFeatures { buildConfig = true }
    defaultConfig {
        buildConfigField("String", "SUPABASE_URL", "\"${localConfig.getProperty("supabase.url", "")}\"")
        buildConfigField("String", "SUPABASE_PUBLIC_KEY", "\"${localConfig.getProperty("supabase.publicKey", "")}\"")
        buildConfigField("String", "MAP_STYLE_URL", "\"${localConfig.getProperty("map.styleUrl", "")}\"")
        buildConfigField("String", "FCM_APP_ID", "\"${localConfig.getProperty("fcm.appId", "")}\"")
        buildConfigField("String", "FCM_API_KEY", "\"${localConfig.getProperty("fcm.apiKey", "")}\"")
        buildConfigField("String", "FCM_PROJECT_ID", "\"${localConfig.getProperty("fcm.projectId", "")}\"")
        buildConfigField("String", "FCM_SENDER_ID", "\"${localConfig.getProperty("fcm.senderId", "")}\"")
        buildConfigField("String", "LOCAL_TEST_TOKEN", "\"${localConfig.getProperty("localTest.token", "")}\"")
        buildConfigField("String", "LOCAL_TEST_USER", "\"${localConfig.getProperty("localTest.user", "")}\"")
        buildConfigField("String", "LOCAL_TEST_SESSION", "\"${localConfig.getProperty("localTest.session", "")}\"")
        buildConfigField("String", "LOCAL_TEST_INVITE", "\"${localConfig.getProperty("localTest.invite", "")}\"")
    }
}

dependencies {
    val composeBom = platform("androidx.compose:compose-bom:2025.10.00")
    implementation(composeBom)
    androidTestImplementation(composeBom)
    implementation("androidx.activity:activity-compose:1.11.0")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.camera:camera-core:1.6.0")
    implementation("androidx.camera:camera-camera2:1.6.0")
    implementation("androidx.camera:camera-lifecycle:1.6.0")
    implementation("androidx.camera:camera-view:1.6.0")
    implementation("com.google.mlkit:barcode-scanning:17.3.0")
    implementation("com.google.guava:guava:33.3.1-android")
    implementation("org.maplibre.gl:android-sdk-opengl:13.8.0")
    implementation("com.squareup.okhttp3:okhttp:5.3.0")
    implementation(platform("com.google.firebase:firebase-bom:35.3.0"))
    implementation("com.google.firebase:firebase-messaging")
    androidTestImplementation("androidx.test.ext:junit:1.3.0")
    androidTestImplementation("androidx.test.espresso:espresso-core:3.7.0")
    androidTestImplementation("androidx.compose.ui:ui-test-junit4")
    debugImplementation("androidx.compose.ui:ui-test-manifest")
    testImplementation("junit:junit:4.13.2")
}
