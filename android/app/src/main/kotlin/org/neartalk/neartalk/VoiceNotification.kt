// SPDX-License-Identifier: GPL-3.0-or-later

package org.neartalk.neartalk

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat

/**
 * Incoming voice outside the app (OQ-001, ADR-0014, TD-020): "X quiere
 * hablarte" while the app is not in front, or "X está hablando · sin sonido"
 * with the screen locked. Texts and button labels come from Dart (l10n); the
 * lock screen only ever sees the generic public version, with the same
 * buttons but no name (OQ-009). Buttons go through immutable PendingIntents
 * to the non-exported receiver.
 */
object VoiceNotification {
    private const val ID = 47122
    private const val CHANNEL_ID = "neartalk_voice"

    const val ACTION_LISTEN = "org.neartalk.neartalk.action.VOICE_LISTEN"
    const val ACTION_REJECT = "org.neartalk.neartalk.action.VOICE_REJECT"
    const val ACTION_DND = "org.neartalk.neartalk.action.VOICE_DND"
    const val ACTION_BLOCK = "org.neartalk.neartalk.action.VOICE_BLOCK"
    const val EXTRA_SESSION_ID = "sessionId"

    /** Dart action names, in the order of their request codes. */
    private val actions = mapOf(
        "listen" to ACTION_LISTEN,
        "reject" to ACTION_REJECT,
        "doNotDisturb" to ACTION_DND,
        "block" to ACTION_BLOCK,
    )

    fun dartName(intentAction: String): String? =
        actions.entries.firstOrNull { it.value == intentAction }?.key

    fun show(context: Context, args: Map<*, *>) {
        val manager = NotificationManagerCompat.from(context)
        // Without POST_NOTIFICATIONS the request stays in-app only (spec §12).
        if (!manager.areNotificationsEnabled()) return
        ensureChannel(context)

        val sessionId = (args["sessionId"] as Number).toLong()
        val title = args["title"] as String
        val text = args["text"] as String
        val publicText = args["publicText"] as String
        val kind = args["kind"] as String
        val buttons = (args["actions"] as List<*>).mapNotNull { button ->
            val map = button as? Map<*, *> ?: return@mapNotNull null
            val name = map["action"] as? String ?: return@mapNotNull null
            val intentAction = actions[name] ?: return@mapNotNull null
            val label = map["label"] as? String ?: return@mapNotNull null
            NotificationCompat.Action(
                0,
                label,
                PendingIntent.getBroadcast(
                    context,
                    10 + actions.keys.indexOf(name),
                    Intent(context, NotificationActionReceiver::class.java).apply {
                        action = intentAction
                        putExtra(EXTRA_SESSION_ID, sessionId)
                    },
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                ),
            )
        }

        val openApp = PendingIntent.getActivity(
            context,
            20,
            Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            },
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

        fun base() = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_neartalk)
            .setCategory(NotificationCompat.CATEGORY_MESSAGE)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setContentIntent(openApp)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .also { builder ->
                // The receiver rejects an unanswered request after 10 s; never
                // leave its notice behind if Dart could not clear it.
                if (kind == "ask") builder.setTimeoutAfter(12_000)
                buttons.forEach(builder::addAction)
            }

        val publicVersion = base()
            .setContentTitle("NearTalk")
            .setContentText(publicText)
            .build()

        val notification = base()
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(text))
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setPublicVersion(publicVersion)
            .build()

        try {
            manager.notify(ID, notification)
        } catch (_: SecurityException) {
            // Permission revoked between the check and the post: in-app only.
        }
    }

    fun clear(context: Context) {
        NotificationManagerCompat.from(context).cancel(ID)
    }

    private fun ensureChannel(context: Context) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        // High importance for a heads-up; vibration, no sound: never a voice
        // or a ring that people around would hear (ADR-0014).
        val channel = NotificationChannel(
            CHANNEL_ID,
            "Voz entrante",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Solicitudes y transmisiones de tus contactos"
            lockscreenVisibility = Notification.VISIBILITY_PRIVATE
            setSound(null, null)
            enableVibration(true)
            setShowBadge(false)
        }
        manager.createNotificationChannel(channel)
    }
}
