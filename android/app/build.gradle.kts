plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "ru.aniparser.aniparser_mobile"
    compileSdk = 36
    buildToolsVersion = "36.0.0"
    ndkVersion = "30.0.16248370"

    externalNativeBuild.cmake {
        path = file("../../native/CMakeLists.txt")
        version = "4.1.2"
    }

    sourceSets.getByName("main").jniLibs.srcDir("../../out/android-ffmpeg/jniLibs")
    sourceSets.getByName("main").jniLibs.srcDir("../../out/android-ytdlp/jniLibs")
    sourceSets.getByName("main").java.srcDir("../../third_party/aniparser_core/bindings/jvm")
    sourceSets.getByName("main").assets.srcDir("../../out/android-ytdlp/assets")
    // The core launches its media tools from nativeLibraryDir.
    packaging.jniLibs.useLegacyPackaging = true

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        val supportedAbis = mapOf("android-arm64" to "arm64-v8a", "android-x64" to "x86_64")
        val requested = providers.gradleProperty("target-platform").orNull
        ndk.abiFilters.addAll(requested?.split(",")?.mapNotNull(supportedAbis::get) ?: supportedAbis.values)
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "ru.aniparser.aniparser_mobile"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = maxOf(28, flutter.minSdkVersion)
        targetSdk = 36
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    val signingDir = providers.environmentVariable("ANIPARSER_SIGNING_DIR").orNull
    if (signingDir != null) {
        signingConfigs.create("distribution") {
            val directory = file(signingDir)
            storeFile = directory.resolve("release.p12")
            storeType = "PKCS12"
            storePassword = directory.resolve("password").readText().trim()
            keyAlias = "aniparser-mobile"
            keyPassword = storePassword
        }
        buildTypes.getByName("release").signingConfig = signingConfigs.getByName("distribution")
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

// Local builds without a Firebase project retain periodic inbox checks.
if (file("google-services.json").isFile) {
    apply(plugin = "com.google.gms.google-services")
}

dependencies {
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20240303")
    implementation(platform("com.google.firebase:firebase-bom:34.7.0"))
    implementation("com.google.firebase:firebase-messaging")
}
