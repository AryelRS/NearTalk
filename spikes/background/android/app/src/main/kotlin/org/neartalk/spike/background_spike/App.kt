// SPDX-License-Identifier: GPL-3.0-or-later
// F0.4 spike (ADR-0002): one FlutterEngine for the whole process, created with
// the Application so it runs with or without an Activity. Throwaway code.

package org.neartalk.spike.background_spike

import android.app.Application
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor

const val ENGINE_ID = "core"

class App : Application() {
    lateinit var bridge: Bridge
        private set

    override fun onCreate() {
        super.onCreate()
        val engine = FlutterEngine(this)
        // Channels first, so Dart's main() can use them right away.
        bridge = Bridge(this, engine.dartExecutor.binaryMessenger)
        engine.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
        FlutterEngineCache.getInstance().put(ENGINE_ID, engine)
    }
}
