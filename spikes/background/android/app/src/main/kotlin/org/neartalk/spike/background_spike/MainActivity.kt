// SPDX-License-Identifier: GPL-3.0-or-later
// F0.4 spike: the Activity only draws; it attaches to the app-scoped engine and
// never destroys it. Throwaway code.

package org.neartalk.spike.background_spike

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    private val bridge get() = (application as App).bridge

    override fun getCachedEngineId(): String = ENGINE_ID

    override fun shouldDestroyEngineWithHost(): Boolean = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // `am start` from run.sh wakes the screen; showing over the lock screen
        // is only for the sender (keepScreenOn), so a locked receiver is really
        // behind the keyguard.
        setTurnScreenOn(true)
        bridge.attach(this)
        bridge.onLaunch(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        bridge.onLaunch(intent)
    }

    override fun onDestroy() {
        bridge.detach(this)
        super.onDestroy()
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        bridge.onPermissionResult(grantResults.firstOrNull() == android.content.pm.PackageManager.PERMISSION_GRANTED)
    }
}
