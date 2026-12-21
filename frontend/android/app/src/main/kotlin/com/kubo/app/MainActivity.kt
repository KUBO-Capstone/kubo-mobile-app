package com.kubo.app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.content.pm.PackageInfo
import android.os.Build
import android.os.Bundle
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.Locale

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createUpdatesChannel()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kubo/app_update").setMethodCallHandler { call, result ->
            when (call.method) {
                "downloadPath" -> result.success(updateFile().absolutePath)
                "install" -> {
                    val build = call.argument<Int>("build") ?: 0
                    val problem = installUpdate(build)
                    if (problem == null) result.success(null) else result.error(problem, null, null)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kubo/maps").setMethodCallHandler { call, result ->
            val latitude = call.argument<Double>("latitude")
            val longitude = call.argument<Double>("longitude")
            when {
                call.method != "open" -> result.notImplemented()
                latitude == null || longitude == null -> result.error("no_point", null, null)
                else -> result.success(openMap(latitude, longitude, call.argument<String>("label")))
            }
        }
    }

    /**
     * Shows a point in a maps app (lib/shared/data/maps_launcher.dart): a geo:
     * link, which Android offers to every maps app on the phone, else the
     * Google Maps page in a browser. False when nothing could open either.
     */
    private fun openMap(latitude: Double, longitude: Double, label: String?): Boolean {
        val point = String.format(Locale.US, "%.6f,%.6f", latitude, longitude)
        // The label sits in brackets after the point, and Uri.encode keeps
        // ( and ), so a name with brackets in it would end the label early.
        val name = label?.trim()?.takeIf { it.isNotEmpty() }
            ?.let { "(" + Uri.encode(it).replace("(", "%28").replace(")", "%29") + ")" } ?: ""
        val links = listOf("geo:$point?q=$point$name", "https://www.google.com/maps/search/?api=1&query=$point")
        for (link in links) {
            try {
                startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(link)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (_: ActivityNotFoundException) {
                // Nothing handles this link; try the next one.
            }
        }
        return false
    }

    // High importance, so an offer makes a sound and shows over other apps.
    // Creating a channel that already exists changes nothing but its name.
    private fun createUpdatesChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            getString(R.string.updates_channel_id),
            getString(R.string.updates_channel_name),
            NotificationManager.IMPORTANCE_HIGH,
        )
        getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
    }

    // App updates (lib/shared/data/app_updates.dart): the app downloads the
    // APK to this file, then asks for it to be installed. Inside the app's
    // cache, the folder UpdateFileProvider shares (res/xml/update_paths.xml).
    private fun updateFile(): File = File(cacheDir, "updates").apply { mkdirs() }.resolve("kubo-update.apk")

    /**
     * Opens Android's installer on the downloaded APK, after checking it is
     * this app at [build] or newer. Null when the installer opened; else what
     * is wrong: not_an_apk, other_app or older_build. Android itself asks to
     * allow installs from Kubo the first time, and refuses an APK signed with
     * another key.
     */
    private fun installUpdate(build: Int): String? {
        val file = updateFile()
        val info: PackageInfo = (if (file.isFile) packageManager.getPackageArchiveInfo(file.path, 0) else null)
            ?: return "not_an_apk"
        if (info.packageName != packageName) return "other_app"
        val versionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) info.longVersionCode else @Suppress("DEPRECATION") info.versionCode.toLong()
        if (versionCode < build) return "older_build"
        // Served by UpdateFileProvider, the provider with this authority.
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", file)
        val intent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, "application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(intent)
        return null
    }
}
