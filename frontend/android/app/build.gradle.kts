import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Crash reports and notifications need the team's Firebase file
// (docs/firebase.md). Without it the app still builds, with both off.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
    apply(plugin = "com.google.firebase.crashlytics")
}

// Where Kubo's signing key is and its passwords (docs/app_updates.md). Never
// in git. Android installs an update only over an app signed with the same
// key, so every release has to use this one.
val releaseKey = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}
val releaseKeyProblem = when {
    releaseKey.isEmpty -> "frontend/android/key.properties is missing"
    listOf("storeFile", "storePassword", "keyAlias", "keyPassword").any { releaseKey.getProperty(it).isNullOrBlank() } ->
        "frontend/android/key.properties needs storeFile, storePassword, keyAlias and keyPassword"
    !rootProject.file(releaseKey.getProperty("storeFile")).exists() ->
        "there is no key at the storeFile in frontend/android/key.properties (write the path with / and not \\)"
    else -> null
}

android {
    namespace = "com.kubo.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = "28.2.13676358"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.kubo.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // The server whose share links (https://<host>/s/<code>) open the app
        // (AndroidManifest.xml). The hosted backend unless built with
        // -PkuboShareHost=<host>; it must serve /.well-known/assetlinks.json
        // for links to open the app without asking (docs/share_links.md).
        manifestPlaceholders["shareHost"] =
            (project.findProperty("kuboShareHost") as String?) ?: "kubo-mobile-app.onrender.com"
    }

    signingConfigs {
        if (releaseKeyProblem == null) {
            create("release") {
                storeFile = rootProject.file(releaseKey.getProperty("storeFile"))
                storePassword = releaseKey.getProperty("storePassword")
                keyAlias = releaseKey.getProperty("keyAlias")
                keyPassword = releaseKey.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release")
        }
    }
}

// Without the key a release build stops here, rather than give an APK that
// cannot update the app people have. Debug builds do not need it.
gradle.taskGraph.whenReady {
    val releasing = allTasks.any { it.project == project && it.name in setOf("packageRelease", "packageReleaseBundle") }
    if (releasing && releaseKeyProblem != null) {
        throw GradleException("Cannot sign a release of Kubo: $releaseKeyProblem. See docs/app_updates.md, \"The signing key\".")
    }
}

flutter {
    source = "../.."
}
