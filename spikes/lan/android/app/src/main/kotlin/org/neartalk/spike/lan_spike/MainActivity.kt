// SPDX-License-Identifier: GPL-3.0-or-later
// F0.2 spike (ADR-0007): thin NsdManager bridge. Throwaway code, not product code.

package org.neartalk.spike.lan_spike

import android.content.Context
import android.content.pm.PackageManager
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

private const val SERVICE_TYPE = "_ntspike._tcp."

class MainActivity : FlutterActivity() {
    private val main = Handler(Looper.getMainLooper())
    private lateinit var nsd: NsdManager
    private var events: EventChannel.EventSink? = null
    private var multicastLock: WifiManager.MulticastLock? = null
    private var ownName: String? = null
    private var registration: NsdManager.RegistrationListener? = null
    private var discovery: NsdManager.DiscoveryListener? = null

    // Before API 34 NsdManager resolves one service at a time: queue them.
    private val resolveQueue = ArrayDeque<NsdServiceInfo>()
    private var resolving = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Unattended runs: `am start` wakes the screen and shows the app over the
        // lock screen, and the screen then stays on. adb's `svc power stayon`
        // stops applying once `dumpsys battery unplug` simulates battery power,
        // and MIUI refuses `settings put system screen_off_timeout` and input
        // injection from the shell.
        setShowWhenLocked(true)
        setTurnScreenOn(true)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        nsd = getSystemService(NsdManager::class.java)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        EventChannel(messenger, "spike/nsd/events").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
                    events = sink
                }

                override fun onCancel(arguments: Any?) {
                    events = null
                }
            },
        )

        MethodChannel(messenger, "spike/nsd").setMethodCallHandler { call, result ->
            when (call.method) {
                "deviceInfo" -> result.success(
                    mapOf(
                        "manufacturer" to Build.MANUFACTURER,
                        "model" to Build.MODEL,
                        "release" to Build.VERSION.RELEASE,
                        "sdk" to Build.VERSION.SDK_INT,
                    ),
                )
                "acquireMulticastLock" -> {
                    val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                    multicastLock = wifi.createMulticastLock("ntspike").apply {
                        setReferenceCounted(false)
                        acquire()
                    }
                    result.success(null)
                }
                "register" -> {
                    register(call.argument<String>("name")!!, call.argument<Int>("port")!!)
                    result.success(null)
                }
                "startDiscovery" -> {
                    startDiscovery()
                    result.success(null)
                }
                "stopDiscovery" -> {
                    stopDiscovery()
                    result.success(null)
                }
                "requestNearbyWifiPermission" -> {
                    // Android 16 opt-in local network protection uses NEARBY_WIFI_DEVICES (R-017).
                    if (Build.VERSION.SDK_INT >= 33 &&
                        checkSelfPermission("android.permission.NEARBY_WIFI_DEVICES") !=
                        PackageManager.PERMISSION_GRANTED
                    ) {
                        requestPermissions(arrayOf("android.permission.NEARBY_WIFI_DEVICES"), 1)
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun emit(event: Map<String, Any?>) {
        main.post { events?.success(event) }
    }

    private fun register(name: String, port: Int) {
        ownName = name
        val info = NsdServiceInfo().apply {
            serviceName = name
            serviceType = SERVICE_TYPE
            setPort(port)
        }
        registration = object : NsdManager.RegistrationListener {
            override fun onServiceRegistered(info: NsdServiceInfo) {
                // The system may rename the service on conflicts.
                ownName = info.serviceName
                emit(mapOf("type" to "registered", "name" to info.serviceName))
            }

            override fun onRegistrationFailed(info: NsdServiceInfo, error: Int) =
                emit(mapOf("type" to "error", "where" to "register", "code" to error))

            override fun onServiceUnregistered(info: NsdServiceInfo) {}
            override fun onUnregistrationFailed(info: NsdServiceInfo, error: Int) {}
        }
        nsd.registerService(info, NsdManager.PROTOCOL_DNS_SD, registration)
    }

    private fun startDiscovery() {
        stopDiscovery()
        val listener = object : NsdManager.DiscoveryListener {
            override fun onDiscoveryStarted(type: String) = emit(mapOf("type" to "discoveryStarted"))
            override fun onDiscoveryStopped(type: String) {}
            override fun onStartDiscoveryFailed(type: String, error: Int) =
                emit(mapOf("type" to "error", "where" to "startDiscovery", "code" to error))

            override fun onStopDiscoveryFailed(type: String, error: Int) {}

            override fun onServiceFound(info: NsdServiceInfo) {
                if (info.serviceName == ownName) return
                emit(mapOf("type" to "found", "name" to info.serviceName))
                main.post {
                    resolveQueue.addLast(info)
                    resolveNext()
                }
            }

            override fun onServiceLost(info: NsdServiceInfo) =
                emit(mapOf("type" to "lost", "name" to info.serviceName))
        }
        discovery = listener
        nsd.discoverServices(SERVICE_TYPE, NsdManager.PROTOCOL_DNS_SD, listener)
    }

    private fun stopDiscovery() {
        val listener = discovery ?: return
        discovery = null
        try {
            nsd.stopServiceDiscovery(listener)
        } catch (_: IllegalArgumentException) {
            // Listener was never started or already stopped.
        }
        resolveQueue.clear()
    }

    @Suppress("DEPRECATION") // resolveService is deprecated in API 34 but still works; fine for a spike.
    private fun resolveNext() {
        if (resolving) return
        val next = resolveQueue.removeFirstOrNull() ?: return
        resolving = true
        nsd.resolveService(
            next,
            object : NsdManager.ResolveListener {
                override fun onResolveFailed(info: NsdServiceInfo, error: Int) {
                    emit(mapOf("type" to "error", "where" to "resolve", "name" to info.serviceName, "code" to error))
                    main.post { resolving = false; resolveNext() }
                }

                override fun onServiceResolved(info: NsdServiceInfo) {
                    emit(
                        mapOf(
                            "type" to "resolved",
                            "name" to info.serviceName,
                            "host" to info.host?.hostAddress,
                            "port" to info.port,
                            // Privacy check (OQ-004): which TXT keys does the announcement carry?
                            "txt" to info.attributes.keys.toList(),
                        ),
                    )
                    main.post { resolving = false; resolveNext() }
                }
            },
        )
    }

    override fun onDestroy() {
        stopDiscovery()
        registration?.let { runCatching { nsd.unregisterService(it) } }
        multicastLock?.release()
        super.onDestroy()
    }
}
