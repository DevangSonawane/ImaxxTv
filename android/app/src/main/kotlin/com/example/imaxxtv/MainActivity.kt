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
                    "audioCapabilities" -> result.success(audioCapabilities())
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

    /** Dolby audio this device can decode, or send to the TV / soundbar over HDMI (passthrough). */
    private fun audioCapabilities(): Map<String, Boolean> {
        val types = try {
            android.media.MediaCodecList(android.media.MediaCodecList.ALL_CODECS).codecInfos
                .filter { !it.isEncoder }
                .flatMap { it.supportedTypes.map { t -> t.lowercase() } }
                .toSet()
        } catch (e: Exception) {
            emptySet()
        }
        fun direct(encoding: Int): Boolean {
            if (android.os.Build.VERSION.SDK_INT < 29) return false
            return try {
                val format = android.media.AudioFormat.Builder()
                    .setEncoding(encoding)
                    .setSampleRate(48000)
                    .setChannelMask(android.media.AudioFormat.CHANNEL_OUT_5POINT1)
                    .build()
                val attrs = android.media.AudioAttributes.Builder()
                    .setUsage(android.media.AudioAttributes.USAGE_MEDIA)
                    .setContentType(android.media.AudioAttributes.CONTENT_TYPE_MOVIE)
                    .build()
                android.media.AudioTrack.isDirectPlaybackSupported(format, attrs)
            } catch (e: Exception) {
                false
            }
        }
        return mapOf(
            "dolbyDigital" to ("audio/ac3" in types || direct(android.media.AudioFormat.ENCODING_AC3)),
            "dolbyDigitalPlus" to ("audio/eac3" in types || direct(android.media.AudioFormat.ENCODING_E_AC3)),
            "dolbyAtmos" to ("audio/eac3-joc" in types || direct(android.media.AudioFormat.ENCODING_E_AC3_JOC)),
        )
    }
}
