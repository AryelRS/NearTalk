// SPDX-License-Identifier: GPL-3.0-or-later

package org.neartalk.neartalk

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    // Moves to the Application with the application-scoped engine (ADR-0002, F1.5).
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        KeystoreChannel.register(flutterEngine.dartExecutor.binaryMessenger, applicationContext)
        DeviceChannel.register(flutterEngine.dartExecutor.binaryMessenger, this)
        NsdChannel.register(flutterEngine.dartExecutor.binaryMessenger, applicationContext)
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

    override fun onDestroy() {
        NsdChannel.cleanup()
        super.onDestroy()
    }
}
