// SPDX-License-Identifier: GPL-3.0-or-later
// F0.4 spike (ADR-0002): foreground service that keeps the process, and so the
// app-scoped engine, alive while AVAILABLE. Throwaway code.

package org.neartalk.spike.background_spike

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.IBinder

class ReceiverService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel("available", "Disponible", NotificationManager.IMPORTANCE_LOW),
        )
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = Notification.Builder(this, "available")
            .setSmallIcon(android.R.drawable.stat_sys_headset)
            .setContentTitle("NearTalk spike")
            .setContentText("Disponible para recibir")
            .setContentIntent(open)
            .setOngoing(true)
            .build()
        startForeground(1, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
        // A null intent means the system restarted the service after killing the
        // process: Dart must come back in a conservative state, never resuming audio.
        (application as App).bridge.onServiceStarted(restarted = intent == null)
        return START_STICKY
    }

    override fun onDestroy() {
        (application as App).bridge.onServiceStopped()
        super.onDestroy()
    }
}
