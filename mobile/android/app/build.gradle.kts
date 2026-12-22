import java.util.Properties
import java.util.Base64
import java.net.URI

plugins {
    id("com.android.application")
    id("com.google.gms.google-services")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Read local upload-key settings only on the build machine.
val releaseKeys = Properties().apply {
    val config = rootProject.file("key.properties")
    if (config.isFile) config.inputStream().use { load(it) }
}

android {
    namespace = "com.example.freind_resturent"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.freind_resturent"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // Installed flutter_secure_storage 11.2.0 declares minSdk 24.
        minSdk = maxOf(24, flutter.minSdkVersion)
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("upload") {
            releaseKeys.getProperty("storeFile")?.let { storeFile = rootProject.file(it) }
            storePassword = releaseKeys.getProperty("storePassword")
            keyAlias = releaseKeys.getProperty("keyAlias")
            keyPassword = releaseKeys.getProperty("keyPassword")
        }
    }
    buildTypes {
        release { signingConfig = signingConfigs.getByName("upload") }
    }
}

androidComponents {
    onVariants(selector().withBuildType("release")) { variant ->
        releaseKeys.getProperty("applicationId")?.let { variant.applicationId.set(it) }
    }
}

gradle.taskGraph.whenReady {
    if (allTasks.any { it.project == project && it.name in listOf("packageRelease", "packageReleaseBundle", "signReleaseBundle", "bundleRelease", "assembleRelease") }) {
        val id = releaseKeys.getProperty("applicationId").orEmpty()
        require(id.matches(Regex("[a-z][a-z0-9_]*(\\.[a-z][a-z0-9_]*)+")) && !id.startsWith("com.example.")) {
            "Set the restaurant's permanent applicationId in android/key.properties."
        }
        require(listOf("storeFile","storePassword","keyAlias","keyPassword").all { !releaseKeys.getProperty(it).isNullOrBlank() }
                && rootProject.file(releaseKeys.getProperty("storeFile")).isFile) {
            "Configure the private Play upload keystore in android/key.properties."
        }
        require(releaseKeys.getProperty("keyAlias") != "androiddebugkey") { "Use a dedicated Play upload key." }
        val definitions = providers.gradleProperty("dart-defines").orNull.orEmpty().split(",").filter { it.isNotEmpty() }
            .map { String(Base64.getDecoder().decode(it), Charsets.UTF_8) }
        val api = definitions.lastOrNull { it.startsWith("API_BASE=") }?.substringAfter("=")
        val uri = api?.let { URI(it) }
        require(uri != null && uri.scheme == "https" && !uri.host.isNullOrBlank() && uri.userInfo == null
                && uri.query == null && uri.fragment == null && uri.path.isNullOrEmpty()) {
            "Pass the restaurant HTTPS origin with --dart-define=API_BASE=https://your-host (no trailing slash)."
        }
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

dependencies {
    implementation("net.java.dev.jna:jna:5.18.1@aar")
    implementation("com.alphacephei:vosk-android:0.3.75@aar")
}
