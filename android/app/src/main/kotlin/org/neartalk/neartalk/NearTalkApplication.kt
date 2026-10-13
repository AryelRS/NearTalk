// SPDX-License-Identifier: GPL-3.0-or-later

package org.neartalk.neartalk

import android.app.Application
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor

const val ENGINE_ID = "core"

/**
 * Application-scoped FlutterEngine (ADR-0002).
 *
 * Creates and caches the single engine so Dart code (policy, session, transport,
 * cryptography) runs with or without an Activity, kept alive by ForegroundService
 * while in AVAILABLE or FAVORITES_ONLY states.
 */
class NearTalkApplication : Application() {
    lateinit var engine: FlutterEngine
        private set

    override fun onCreate() {
        super.onCreate()
        engine = FlutterEngine(this)

        // Channels are registered before executing the entrypoint so Dart main()
        // can interact with platform channels immediately.
        KeystoreChannel.register(engine.dartExecutor.binaryMessenger, applicationContext)
        DeviceChannel.register(engine.dartExecutor.binaryMessenger, applicationContext)
        NsdChannel.register(engine.dartExecutor.binaryMessenger, applicationContext)
        ForegroundServiceChannel.register(engine.dartExecutor.binaryMessenger, applicationContext)

        engine.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
        FlutterEngineCache.getInstance().put(ENGINE_ID, engine)
    }
}

