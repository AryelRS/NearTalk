// SPDX-License-Identifier: GPL-3.0-or-later
// F0.4 spike: platform channels owned by the Application, so they work with or
// without an Activity (service, NSD, audio focus, power state, permissions).
// Throwaway code, not product code.

package org.neartalk.spike.background_spike

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

private const val SERVICE_TYPE = "_ntspike._tcp."

class Bridge(private val app: App, messenger: BinaryMessenger) {
    private val main = Handler(Looper.getMainLooper())
    private val nsd = app.getSystemService(NsdManager::class.java)
    private val audio = app.getSystemService(AudioManager::class.java)
    private val power = app.getSystemService(PowerManager::class.java)
    private var activity: Activity? = null
    private var launch: Map<String, Any?>? = null
    private var permissionResult: MethodChannel.Result? = null
    private var focusRequest: AudioFocusRequest? = null
    private val focusChanges = mutableListOf<Int>()
    private var multicastLock: WifiManager.MulticastLock? = null
    private var registration: NsdManager.RegistrationListener? = null
    private var discovery: NsdManager.DiscoveryListener? = null
    private val resolveQueue = ArrayDeque<NsdServiceInfo>()
    private var resolving = false

    // Events raised before Dart listens (e.g. a service restart) are queued.
    private var sink: EventChannel.EventSink? = null
    private val pending = mutableListOf<Map<String, Any?>>()

    init {
        EventChannel(messenger, "spike/bg/events").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    sink = events
                    pending.forEach(events::success)
                    pending.clear()
                }

                override fun onCancel(arguments: Any?) {
                    sink = null
                }
            },
        )
        MethodChannel(messenger, "spike/bg").setMethodCallHandler { call, result ->
            when (call.method) {
                "launch" -> result.success(launch)
                "device" -> result.success(
                    mapOf(
                        "manufacturer" to Build.MANUFACTURER,
                        "model" to Build.MODEL,
                        "release" to Build.VERSION.RELEASE,
                        "sdk" to Build.VERSION.SDK_INT,
                    ),
                )
                "startService" -> {
                    app.startForegroundService(Intent(app, ReceiverService::class.java))
                    result.success(null)
                }
                "stopService" -> {
                    app.stopService(Intent(app, ReceiverService::class.java))
                    result.success(null)
                }
                "keepScreenOn" -> {
                    activity?.run {
                        setShowWhenLocked(true)
                        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                    result.success(activity != null)
                }
                "removeTask" -> {
                    // What swiping the app out of recents does on AOSP; OEM
                    // launchers may also kill the process, so test by hand too.
                    activity?.finishAndRemoveTask()
                    result.success(null)
                }
                "ensurePermission" -> ensurePermission(call.arguments as String, result)
                "requestFocus" -> result.success(requestFocus())
                "abandonFocus" -> {
                    focusRequest?.let(audio::abandonAudioFocusRequest)
                    focusRequest = null
                    result.success(focusChanges.toList())
                }
                "power" -> result.success(
                    mapOf(
                        "interactive" to power.isInteractive,
                        "device_idle" to power.isDeviceIdleMode,
                        "power_save" to power.isPowerSaveMode,
                        "battery_optimized" to !power.isIgnoringBatteryOptimizations(app.packageName),
                    ),
                )
                "multicastLock" -> {
                    if (call.arguments == true) {
                        val wifi = app.getSystemService(Context.WIFI_SERVICE) as WifiManager
                        multicastLock = wifi.createMulticastLock("ntspike").apply {
                            setReferenceCounted(false)
                            acquire()
                        }
                    } else {
                        multicastLock?.release()
                        multicastLock = null
                    }
                    result.success(null)
                }
                "nsdRegister" -> {
                    register(call.argument<String>("name")!!, call.argument<Int>("port")!!)
                    result.success(null)
                }
                "nsdUnregister" -> {
                    registration?.let { runCatching { nsd.unregisterService(it) } }
                    registration = null
                    result.success(null)
                }
                "nsdDiscover" -> {
                    if (call.arguments == true) startDiscovery() else stopDiscovery()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun attach(activity: Activity) {
        this.activity = activity
    }

    fun detach(activity: Activity) {
        if (this.activity === activity) this.activity = null
    }

    fun onLaunch(intent: Intent) {
        val extras = intent.extras ?: return
        @Suppress("DEPRECATION")
        val args = extras.keySet().associateWith { extras.get(it)?.toString() }
        launch = args
        emit(mapOf("type" to "launch", "args" to args))
    }

    fun onServiceStarted(restarted: Boolean) =
        emit(mapOf("type" to "service", "state" to if (restarted) "restarted" else "started"))

    fun onServiceStopped() = emit(mapOf("type" to "service", "state" to "stopped"))

    fun onPermissionResult(granted: Boolean) {
        permissionResult?.success(granted)
        permissionResult = null
    }

    private fun ensurePermission(name: String, result: MethodChannel.Result) {
        if (app.checkSelfPermission(name) == PackageManager.PERMISSION_GRANTED) {
            result.success(true)
            return
        }
        val current = activity
        if (current == null) {
            result.success(false)
            return
        }
        permissionResult = result
        current.requestPermissions(arrayOf(name), 1)
    }

    // DP-014: received voice plays as media; the focus request matches it.
    private fun requestFocus(): Map<String, Any?> {
        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_MEDIA)
            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
            .build()
        val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
            .setAudioAttributes(attrs)
            .setOnAudioFocusChangeListener { focusChanges.add(it) }
            .build()
        focusChanges.clear()
        focusRequest = request
        return mapOf(
            "granted" to (audio.requestAudioFocus(request) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED),
            "mode" to audio.mode,
        )
    }

    private fun emit(event: Map<String, Any?>) {
        main.post {
            val current = sink
            if (current != null) current.success(event) else pending.add(event)
        }
    }

    private fun register(name: String, port: Int) {
        val info = NsdServiceInfo().apply {
            serviceName = name
            serviceType = SERVICE_TYPE
            setPort(port)
        }
        val listener = object : NsdManager.RegistrationListener {
            override fun onServiceRegistered(info: NsdServiceInfo) =
                emit(mapOf("type" to "nsd", "event" to "registered", "name" to info.serviceName))

            override fun onRegistrationFailed(info: NsdServiceInfo, error: Int) =
                emit(mapOf("type" to "nsd", "event" to "error", "code" to error))

            override fun onServiceUnregistered(info: NsdServiceInfo) {}
            override fun onUnregistrationFailed(info: NsdServiceInfo, error: Int) {}
        }
        registration = listener
        nsd.registerService(info, NsdManager.PROTOCOL_DNS_SD, listener)
    }

    private fun startDiscovery() {
        stopDiscovery()
        val listener = object : NsdManager.DiscoveryListener {
            override fun onDiscoveryStarted(type: String) {}
            override fun onDiscoveryStopped(type: String) {}
            override fun onStartDiscoveryFailed(type: String, error: Int) =
                emit(mapOf("type" to "nsd", "event" to "error", "code" to error))

            override fun onStopDiscoveryFailed(type: String, error: Int) {}

            override fun onServiceFound(info: NsdServiceInfo) {
                main.post {
                    resolveQueue.addLast(info)
                    resolveNext()
                }
            }

            override fun onServiceLost(info: NsdServiceInfo) =
                emit(mapOf("type" to "nsd", "event" to "lost", "name" to info.serviceName))
        }
        discovery = listener
        nsd.discoverServices(SERVICE_TYPE, NsdManager.PROTOCOL_DNS_SD, listener)
    }

    private fun stopDiscovery() {
        val listener = discovery ?: return
        discovery = null
        runCatching { nsd.stopServiceDiscovery(listener) }
        resolveQueue.clear()
    }

    @Suppress("DEPRECATION") // resolveService still works before API 34's replacement.
    private fun resolveNext() {
        if (resolving) return
        val next = resolveQueue.removeFirstOrNull() ?: return
        resolving = true
        nsd.resolveService(
            next,
            object : NsdManager.ResolveListener {
                override fun onResolveFailed(info: NsdServiceInfo, error: Int) {
                    main.post {
                        resolving = false
                        resolveNext()
                    }
                }

                override fun onServiceResolved(info: NsdServiceInfo) {
                    emit(
                        mapOf(
                            "type" to "nsd",
                            "event" to "resolved",
                            "name" to info.serviceName,
                            "host" to info.host?.hostAddress,
                            "port" to info.port,
                        ),
                    )
                    main.post {
                        resolving = false
                        resolveNext()
                    }
                }
            },
        )
    }
}
