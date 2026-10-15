// SPDX-License-Identifier: GPL-3.0-or-later

package org.neartalk.neartalk

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build

/**
 * Receives immutable PendingIntent action clicks from the persistent foreground
 * notification (Do Not Disturb and Disconnect) and from the incoming-voice
 * notification (VoiceNotification), and forwards them to Dart.
 */
class NotificationActionReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION_DND = "org.neartalk.neartalk.action.DND"
        const val ACTION_DISCONNECT = "org.neartalk.neartalk.action.DISCONNECT"
    }

    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        when (action) {
            ACTION_DND -> ForegroundServiceChannel.handleNotificationAction("dnd")
            ACTION_DISCONNECT -> ForegroundServiceChannel.handleNotificationAction("disconnect")
            else -> {
                val name = VoiceNotification.dartName(action) ?: return
                if (!intent.hasExtra(VoiceNotification.EXTRA_SESSION_ID)) return
                // API 31+ asks for the unlock itself (setAuthenticationRequired).
                if (name == "block" &&
                    Build.VERSION.SDK_INT < Build.VERSION_CODES.S &&
                    VoiceNotification.isLocked(context)
                ) {
                    return
                }
                val sessionId = intent.getLongExtra(VoiceNotification.EXTRA_SESSION_ID, 0)
                ForegroundServiceChannel.handleVoiceAction(name, sessionId)
            }
        }
    }
}
