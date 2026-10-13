// SPDX-License-Identifier: GPL-3.0-or-later

package org.neartalk.neartalk

import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

/**
 * Main Activity attaching to the application-scoped FlutterEngine (ADR-0002).
 *
 * It only acts as the UI host and never destroys the underlying engine,
 * allowing background audio reception and network sockets to continue uninterrupted.
 */
class MainActivity : FlutterActivity() {
    override fun getCachedEngineId(): String = ENGINE_ID

    override fun shouldDestroyEngineWithHost(): Boolean = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        DeviceChannel.attach(this)
    }

    override fun onDestroy() {
        DeviceChannel.detach()
        super.onDestroy()
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        if (!DeviceChannel.onRequestPermissionsResult(requestCode, grantResults)) {
            super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        }
    }
}
