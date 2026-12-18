package com.example.imaxxtv

import android.app.UiModeManager
import android.content.Context
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Tells Dart whether we run on a television (Android TV / Google TV / Fire TV),
        // so one APK can show the phone UI or the big-screen UI.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "imaxx/platform")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isTelevision" -> result.success(isTelevision())
                    "tvPlatform" -> result.success(tvPlatform())
                    else -> result.notImplemented()
                }
            }
    }

    // Platform names the API expects on sign-in. Jio set-top boxes (JioTele OS) are told
    // apart by the maker name; check this on a real box.
    private fun tvPlatform(): String = when {
        packageManager.hasSystemFeature("amazon.hardware.fire_tv") -> "fire_tv"
        Build.MANUFACTURER.contains("jio", ignoreCase = true) ||
            Build.BRAND.contains("jio", ignoreCase = true) -> "jio_stb"
        else -> "android_tv"
    }

    private fun isTelevision(): Boolean {
        val ui = getSystemService(Context.UI_MODE_SERVICE) as UiModeManager
        if (ui.currentModeType == Configuration.UI_MODE_TYPE_TELEVISION) return true
        val pm = packageManager
        return pm.hasSystemFeature(PackageManager.FEATURE_LEANBACK) ||
            pm.hasSystemFeature("amazon.hardware.fire_tv")
    }
}
