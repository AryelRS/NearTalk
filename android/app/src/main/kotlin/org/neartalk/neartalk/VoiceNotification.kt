// SPDX-License-Identifier: GPL-3.0-or-later

package org.neartalk.neartalk

import android.app.KeyguardManager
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
 * hablarte" while the app is not in front, "X está hablando · sin sonido"
 * with the screen locked, or "Escuchando a X…" while it plays in the
 * background. Texts and button labels come from Dart (l10n).
 *
 * The name never reaches the lock screen (OQ-009). Android only shows the
 * public version when the user hides sensitive content, which is not the
 * default, so the notice itself carries no name while the keyguard is up
 * and is redacted again as soon as the screen goes off. Buttons go through
 * immutable PendingIntents to the non-exported receiver.
 */
object VoiceNotification {
    private const val ID = 47122
    private const val CHANNEL_ID = "neartalk_voice"

    // The receiver rejects an unanswered request after 10 s; a transmission
    // lasts 120 s at most on either end (protocol v1 §11). Never leave a
    // notice behind if Dart could not clear it (ADR-0014: no trace).
    private const val ASK_TIMEOUT_MS = 12_000L
    private const val LIVE_TIMEOUT_MS = 130_000L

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

    /** The notice on screen, kept to redact and reveal it again. */
    private var current: Map<*, *>? = null

    fun dartName(intentAction: String): String? =
        actions.entries.firstOrNull { it.value == intentAction }?.key

    /** Permission and channel switches are checked afresh for each request. */
    fun canNotify(context: Context): Boolean {
        if (!NotificationManagerCompat.from(context).areNotificationsEnabled()) return false
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channel = manager.getNotificationChannel(CHANNEL_ID) ?: return true
        return channel.importance != NotificationManager.IMPORTANCE_NONE
    }

    fun isLocked(context: Context): Boolean =
        (context.getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager)
            ?.isKeyguardLocked ?: true

    fun show(context: Context, args: Map<*, *>) {
        current = args
        post(context, args, redacted = isLocked(context))
    }

    /** The screen went off: the name goes before the keyguard comes. */
    fun redact(context: Context) {
        current?.let { post(context, it, redacted = true) }
    }

    /** The screen was unlocked: the name is back. */
    fun reveal(context: Context) {
        current?.let { post(context, it, redacted = false) }
    }

    fun clear(context: Context) {
        current = null
        NotificationManagerCompat.from(context).cancel(ID)
    }

    private fun post(context: Context, args: Map<*, *>, redacted: Boolean) {
        val manager = NotificationManagerCompat.from(context)
        // Without POST_NOTIFICATIONS the request stays in-app only (spec §12).
        if (!manager.areNotificationsEnabled()) return
        ensureChannel(context)

        val sessionId = (args["sessionId"] as Number).toLong()
        val publicText = args["publicText"] as String
        val title = if (redacted) "NearTalk" else args["title"] as String
        val text = if (redacted) publicText else args["text"] as String
        val timeout = if (args["kind"] == "ask") ASK_TIMEOUT_MS else LIVE_TIMEOUT_MS
        val buttons = (args["actions"] as List<*>).mapNotNull { button ->
            val map = button as? Map<*, *> ?: return@mapNotNull null
            val name = map["action"] as? String ?: return@mapNotNull null
            val intentAction = actions[name] ?: return@mapNotNull null
            val label = map["label"] as? String ?: return@mapNotNull null
            val intent = PendingIntent.getBroadcast(
                context,
                10 + actions.keys.indexOf(name),
                Intent(context, NotificationActionReceiver::class.java).apply {
                    action = intentAction
                    putExtra(EXTRA_SESSION_ID, sessionId)
                },
                // A button of the notice this one replaces must not act on
                // the new session: cancel it rather than update it.
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_CANCEL_CURRENT,
            )
            NotificationCompat.Action.Builder(0, label, intent)
                // A permanent, silent block needs the owner, not whoever
                // holds the locked phone (API 31+; the receiver checks
                // the keyguard below that).
                .setAuthenticationRequired(name == "block")
                .build()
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
            .setLocalOnly(true) // never bridged to a watch
            .setTimeoutAfter(timeout)
            .also { builder -> buttons.forEach(builder::addAction) }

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
