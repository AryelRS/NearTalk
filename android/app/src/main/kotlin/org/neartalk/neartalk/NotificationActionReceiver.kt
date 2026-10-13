// SPDX-License-Identifier: GPL-3.0-or-later

package org.neartalk.neartalk

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Receives immutable PendingIntent action clicks from the persistent foreground
 * notification (Do Not Disturb and Disconnect) and forwards them to Dart.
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
        }
    }
}

