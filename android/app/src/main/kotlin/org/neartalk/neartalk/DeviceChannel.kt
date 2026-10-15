// SPDX-License-Identifier: GPL-3.0-or-later

package org.neartalk.neartalk

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.view.WindowManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.net.Inet4Address
import java.net.NetworkInterface

/**
 * Device facts Dart cannot read on its own: the IPv4 networks of the Wi-Fi and
 * hotspot interfaces with their prefix length (protocol v1 §4.3, §7.1),
 * FLAG_SECURE for the screen that shows the pairing QR (ADR-0006 C3),
 * runtime microphone permission for PTT (FR-003, F1.7), runtime notification
 * permission for persistent foreground receiver (FR-006, F1.8), and the
 * app's system settings for permissions denied for good.
 */
object DeviceChannel {
    private const val CHANNEL = "org.neartalk/device"
    private const val RECORD_AUDIO_REQUEST_CODE = 47120
    private const val POST_NOTIFICATIONS_REQUEST_CODE = 47122

    // Wi-Fi client (wlan0) and hotspot host (wlan1, ap0, swlan0), seen in F0.2/F0.3.
    private val WIFI = Regex("^(wlan|ap|swlan)\\d*$")

    private var appContext: Context? = null
    private var currentActivity: Activity? = null
    private var pendingPermissionResult: MethodChannel.Result? = null

    fun register(messenger: BinaryMessenger, context: Context) {
        appContext = context.applicationContext
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            try {
                handle(call, result)
            } catch (e: Exception) {
                result.error("unavailable", e.message, null)
            }
        }
    }

    fun attach(activity: Activity) {
        currentActivity = activity
    }

    fun detach() {
        currentActivity = null
    }

    fun onRequestPermissionsResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (requestCode == RECORD_AUDIO_REQUEST_CODE || requestCode == POST_NOTIFICATIONS_REQUEST_CODE) {
            val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingPermissionResult?.success(granted)
            pendingPermissionResult = null
            return true
        }
        return false
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        val context = appContext ?: currentActivity ?: run {
            result.error("unavailable", "No context available", null)
            return
        }

        when (call.method) {
            "localNetworks" -> result.success(localNetworks())
            "setSecure" -> {
                val act = currentActivity
                if (act != null) {
                    if (call.arguments as Boolean) {
                        act.window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    } else {
                        act.window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                    result.success(null)
                } else {
                    result.success(null)
                }
            }
            "keepScreenOn" -> {
                val act = currentActivity
                if (act != null) {
                    if (call.arguments as Boolean) {
                        act.window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    } else {
                        act.window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                    result.success(null)
                } else {
                    result.success(null)
                }
            }
            "openAppSettings" -> {
                val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.fromParts("package", context.packageName, null)
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK
                }
                context.startActivity(intent)
                result.success(null)
            }
            "hasRecordAudioPermission" -> {
                val granted = ContextCompat.checkSelfPermission(
                    context,
                    Manifest.permission.RECORD_AUDIO,
                ) == PackageManager.PERMISSION_GRANTED
                result.success(granted)
            }
            "requestRecordAudioPermission" -> {
                val act = currentActivity
                if (ContextCompat.checkSelfPermission(
                        context,
                        Manifest.permission.RECORD_AUDIO,
                    ) == PackageManager.PERMISSION_GRANTED) {
                    result.success(true)
                } else if (act != null) {
                    pendingPermissionResult = result
                    ActivityCompat.requestPermissions(
                        act,
                        arrayOf(Manifest.permission.RECORD_AUDIO),
                        RECORD_AUDIO_REQUEST_CODE,
                    )
                } else {
                    result.success(false)
                }
            }
            "hasNotificationPermission" -> {
                val granted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    ContextCompat.checkSelfPermission(
                        context,
                        Manifest.permission.POST_NOTIFICATIONS,
                    ) == PackageManager.PERMISSION_GRANTED
                } else {
                    true
                }
                result.success(granted)
            }
            "canNotifyVoice" -> result.success(VoiceNotification.canNotify(context))
            "requestNotificationPermission" -> {
                val act = currentActivity
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
                    ContextCompat.checkSelfPermission(
                        context,
                        Manifest.permission.POST_NOTIFICATIONS,
                    ) == PackageManager.PERMISSION_GRANTED) {
                    result.success(true)
                } else if (act != null) {
                    pendingPermissionResult = result
                    ActivityCompat.requestPermissions(
                        act,
                        arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                        POST_NOTIFICATIONS_REQUEST_CODE,
                    )
                } else {
                    result.success(false)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun localNetworks(): List<Map<String, Any>> =
        NetworkInterface.getNetworkInterfaces()?.toList().orEmpty()
            .filter { it.isUp && !it.isLoopback && WIFI.matches(it.name) }
            .flatMap { nif ->
                nif.interfaceAddresses
                    .filter { it.address is Inet4Address }
                    .map {
                        mapOf(
                            "interface" to nif.name,
                            "address" to it.address.hostAddress!!,
                            "prefixLength" to it.networkPrefixLength.toInt(),
                        )
                    }
            }
}
