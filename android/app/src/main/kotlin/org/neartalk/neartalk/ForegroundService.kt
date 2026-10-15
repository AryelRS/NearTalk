// SPDX-License-Identifier: GPL-3.0-or-later

package org.neartalk.neartalk

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat

/**
 * Foreground service that keeps the app process and application-scoped FlutterEngine
 * alive while in AVAILABLE or FAVORITES_ONLY states (ADR-0002, spec §12).
 *
 * Exposes persistent notification with immutable PendingIntent quick actions
 * for "No molestar" (DND) and "Desconectar" (Disconnect), and provides private
 * lockscreen visibility with a generic public version (OQ-009).
 */
class ForegroundService : Service() {
    companion object {
        const val NOTIFICATION_ID = 47121
        const val CHANNEL_ID = "neartalk_service"

        const val ACTION_START = "org.neartalk.neartalk.action.START"
        const val ACTION_UPDATE = "org.neartalk.neartalk.action.UPDATE"
        const val ACTION_STOP = "org.neartalk.neartalk.action.STOP"

        const val EXTRA_STATE = "state"

        var isRunning = false
            private set
    }

    override fun onBind(intent: Intent?): IBinder? = null

    /**
     * Screen off hides the contact's name in the incoming-voice notice
     * before the keyguard shows it (OQ-009); unlocking shows it again and
     * may join a notify-only transmission live (ADR-0014).
     */
    private val screenReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent?) {
            when (intent?.action) {
                Intent.ACTION_SCREEN_OFF -> VoiceNotification.redact(context)
                Intent.ACTION_USER_PRESENT -> {
                    VoiceNotification.reveal(context)
                    ForegroundServiceChannel.onScreenUnlocked()
                }
            }
        }
    }

    override fun onCreate() {
        super.onCreate()
        ensureNotificationChannel()
        // A notice left behind by a killed process (ADR-0014: no trace).
        VoiceNotification.clear(this)
        // Both are protected broadcasts that only the system can send. Not
        // exported would be emulated below API 33 with a permission that
        // SystemUI, the sender of USER_PRESENT, does not hold.
        ContextCompat.registerReceiver(
            this,
            screenReceiver,
            IntentFilter().apply {
                addAction(Intent.ACTION_SCREEN_OFF)
                addAction(Intent.ACTION_USER_PRESENT)
            },
            ContextCompat.RECEIVER_EXPORTED,
        )
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null) {
            // Process was killed by the system and restarted via START_STICKY.
            // Dart will start in a conservative state without resuming orphan audio.
            isRunning = true
            buildAndShowNotification("available")
            ForegroundServiceChannel.onServiceStarted(restarted = true)
            return START_STICKY
        }

        when (intent.action) {
            ACTION_STOP -> {
                isRunning = false
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    stopForeground(STOP_FOREGROUND_REMOVE)
                } else {
                    @Suppress("DEPRECATION")
                    stopForeground(true)
                }
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_UPDATE, ACTION_START -> {
                isRunning = true
                val state = intent.getStringExtra(EXTRA_STATE) ?: "available"
                buildAndShowNotification(state)
                ForegroundServiceChannel.onServiceStarted(restarted = false)
            }
        }

        return START_STICKY
    }

    override fun onDestroy() {
        unregisterReceiver(screenReceiver)
        VoiceNotification.clear(this)
        isRunning = false
        ForegroundServiceChannel.onServiceStopped()
        super.onDestroy()
    }

    private fun ensureNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val channel = NotificationChannel(
                CHANNEL_ID,
                "NearTalk",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "Servicio de recepción en segundo plano"
                lockscreenVisibility = Notification.VISIBILITY_PRIVATE
                setShowBadge(false)
            }
            manager.createNotificationChannel(channel)
        }
    }

    private fun buildAndShowNotification(state: String) {
        val contentText = when (state) {
            "favoritesOnly" -> "Solo favoritos"
            "doNotDisturb" -> "No molestar"
            else -> "Disponible para recibir"
        }

        val openAppIntent = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            },
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

        // Lockscreen generic public version: does not leak caller names or private details (OQ-009).
        val publicNotification = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_neartalk)
            .setContentTitle("NearTalk")
            .setContentText("Servicio activo")
            .setOngoing(true)
            .build()

        val dndIntent = PendingIntent.getBroadcast(
            this,
            1,
            Intent(this, NotificationActionReceiver::class.java).apply {
                action = NotificationActionReceiver.ACTION_DND
            },
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

        val disconnectIntent = PendingIntent.getBroadcast(
            this,
            2,
            Intent(this, NotificationActionReceiver::class.java).apply {
                action = NotificationActionReceiver.ACTION_DISCONNECT
            },
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_neartalk)
            .setContentTitle("NearTalk")
            .setContentText(contentText)
            .setContentIntent(openAppIntent)
            .setOngoing(true)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setPublicVersion(publicNotification)
            .addAction(0, "No molestar", dndIntent)
            .addAction(0, "Desconectar", disconnectIntent)

        val notification = builder.build()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK,
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }
}

