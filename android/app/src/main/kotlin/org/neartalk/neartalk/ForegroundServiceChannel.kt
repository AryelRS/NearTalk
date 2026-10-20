// SPDX-License-Identifier: GPL-3.0-or-later

package org.neartalk.neartalk

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.app.KeyguardManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Platform bridge for foreground receiver service, lockscreen visibility (OQ-009),
 * system Do Not Disturb and calls (OQ-011), and exit reasons for safe degradation (spec §12).
 */
object ForegroundServiceChannel {
    private const val CHANNEL = "org.neartalk/foreground_service"
    private const val PREFS_NAME = "neartalk_service_prefs"
    private const val KEY_SERVICE_RUNNING = "service_running"
    private const val KEY_LAST_EXIT_TIMESTAMP = "last_exit_timestamp"

    private var channel: MethodChannel? = null
    private var appContext: Context? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    fun register(messenger: BinaryMessenger, context: Context) {
        appContext = context.applicationContext
        channel = MethodChannel(messenger, CHANNEL).apply {
            setMethodCallHandler { call, result ->
                try {
                    handle(call, result)
                } catch (e: Exception) {
                    result.error("foreground_service_error", e.message, null)
                }
            }
        }
    }

    fun handleNotificationAction(action: String) {
        mainHandler.post {
            channel?.invokeMethod("onNotificationAction", action)
        }
    }

    fun handleVoiceAction(action: String, sessionId: Long) {
        mainHandler.post {
            channel?.invokeMethod(
                "onVoiceAction",
                mapOf("action" to action, "sessionId" to sessionId),
            )
        }
    }

    fun onScreenUnlocked() {
        mainHandler.post {
            channel?.invokeMethod("onScreenUnlocked", null)
        }
    }

    fun onServiceStarted(restarted: Boolean) {
        mainHandler.post {
            channel?.invokeMethod("onServiceStarted", mapOf("restarted" to restarted))
        }
    }

    fun onServiceStopped() {
        mainHandler.post {
            channel?.invokeMethod("onServiceStopped", null)
        }
    }

    private fun getPrefs(): SharedPreferences? =
        appContext?.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        val context = appContext ?: run {
            result.error("unavailable", "Context not available", null)
            return
        }

        when (call.method) {
            "startService" -> {
                val state = call.argument<String>("state") ?: "available"
                val intent = Intent(context, ForegroundService::class.java).apply {
                    action = ForegroundService.ACTION_START
                    putExtra(ForegroundService.EXTRA_STATE, state)
                }
                ContextCompat.startForegroundService(context, intent)
                getPrefs()?.edit()?.putBoolean(KEY_SERVICE_RUNNING, true)?.apply()
                result.success(null)
            }
            "updateService" -> {
                val state = call.argument<String>("state") ?: "available"
                val intent = Intent(context, ForegroundService::class.java).apply {
                    action = ForegroundService.ACTION_UPDATE
                    putExtra(ForegroundService.EXTRA_STATE, state)
                }
                ContextCompat.startForegroundService(context, intent)
                result.success(null)
            }
            "stopService" -> {
                val intent = Intent(context, ForegroundService::class.java).apply {
                    action = ForegroundService.ACTION_STOP
                }
                context.startService(intent)
                getPrefs()?.edit()?.putBoolean(KEY_SERVICE_RUNNING, false)?.apply()
                result.success(null)
            }
            "isServiceRunning" -> {
                result.success(ForegroundService.isRunning)
            }
            "isSystemDndActive" -> {
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                val dndActive = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && nm != null) {
                    nm.currentInterruptionFilter != NotificationManager.INTERRUPTION_FILTER_ALL
                } else {
                    false
                }
                result.success(dndActive)
            }
            "isInCall" -> {
                // Ringing, a phone call or a VoIP call (also call screening and
                // redirection) all leave the audio mode out of NORMAL. No
                // permission needed (T-17, OQ-011). Unknown counts as a call.
                val am = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
                result.success(am == null || am.mode != AudioManager.MODE_NORMAL)
            }
            "isScreenLocked" -> {
                val km = context.getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
                val isLocked = km?.isKeyguardLocked ?: false
                result.success(isLocked)
            }
            "getLastExitInfo" -> {
                result.success(queryLastExitInfo(context))
            }
            "openBatteryOptimizationSettings" -> {
                openBatterySettings(context)
                result.success(null)
            }
            "showVoiceNotice" -> {
                val args = call.arguments as? Map<*, *>
                if (args == null) {
                    result.error("bad_args", "showVoiceNotice needs a map", null)
                    return
                }
                VoiceNotification.show(context, args)
                result.success(null)
            }
            "clearVoiceNotice" -> {
                VoiceNotification.clear(context)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun queryLastExitInfo(context: Context): Map<String, Any?>? {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val am = context.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
            val exitReasons = am?.getHistoricalProcessExitReasons(context.packageName, 0, 5).orEmpty()
            for (exit in exitReasons) {
                // If the process was terminated by system cleaners (MIUI OneKeyClean,
                // MagicOS iAware LowMem, OS kill) while running or due to resource pressure.
                val isSystemKill = when (exit.reason) {
                    ApplicationExitInfo.REASON_OTHER,
                    ApplicationExitInfo.REASON_LOW_MEMORY,
                    ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE,
                    ApplicationExitInfo.REASON_CRASH_NATIVE -> true
                    else -> false
                }
                if (isSystemKill) {
                    return mapOf(
                        "reason" to exit.reason,
                        "description" to (exit.description ?: ""),
                        "timestamp" to exit.timestamp,
                        "wasKilledBySystem" to true,
                    )
                }
            }
        } else {
            // API 29 fallback using SharedPreferences tracking
            val prefs = getPrefs()
            val wasRunning = prefs?.getBoolean(KEY_SERVICE_RUNNING, false) ?: false
            if (wasRunning && !ForegroundService.isRunning) {
                prefs?.edit()?.putBoolean(KEY_SERVICE_RUNNING, false)?.apply()
                return mapOf(
                    "reason" to -1,
                    "description" to "Terminación inesperada del proceso",
                    "timestamp" to System.currentTimeMillis(),
                    "wasKilledBySystem" to true,
                )
            }
        }
        return null
    }

    private fun openBatterySettings(context: Context) {
        try {
            val intent = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK
            }
            context.startActivity(intent)
        } catch (_: Exception) {
            try {
                val fallbackIntent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.fromParts("package", context.packageName, null)
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK
                }
                context.startActivity(fallbackIntent)
            } catch (_: Exception) {
                // Ignore if device restricts opening settings
            }
        }
    }
}

