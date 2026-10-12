// SPDX-License-Identifier: GPL-3.0-or-later

package org.neartalk.neartalk

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.ArrayDeque

/**
 * Production NSD channel wrapping Android's [NsdManager] (ADR-0007, FR-002).
 * Handles service registration, discovery of `_neartalk._tcp.`, and sequential
 * service resolution required on Android < API 34.
 */
object NsdChannel {
    private const val METHOD_CHANNEL = "org.neartalk/nsd"
    private const val EVENT_CHANNEL = "org.neartalk/nsd/events"
    private const val SERVICE_TYPE = "_neartalk._tcp."

    private val main = Handler(Looper.getMainLooper())
    private var nsdManager: NsdManager? = null
    private var eventSink: EventChannel.EventSink? = null

    private var ownName: String? = null
    private var registrationListener: NsdManager.RegistrationListener? = null
    private var discoveryListener: NsdManager.DiscoveryListener? = null

    // Before API 34 NsdManager resolves one service at a time: queue them.
    private val resolveQueue = ArrayDeque<NsdServiceInfo>()
    private var resolving = false

    fun register(messenger: BinaryMessenger, context: Context) {
        nsdManager = context.getSystemService(Context.NSD_SERVICE) as? NsdManager

        EventChannel(messenger, EVENT_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
                    eventSink = sink
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            },
        )

        MethodChannel(messenger, METHOD_CHANNEL).setMethodCallHandler { call, result ->
            val nsd = nsdManager
            if (nsd == null) {
                result.error("unavailable", "NsdManager not available", null)
                return@setMethodCallHandler
            }
            try {
                handle(call, result, nsd)
            } catch (e: Exception) {
                result.error("error", e.message, null)
            }
        }
    }

    fun cleanup() {
        stopDiscovery()
        unregister()
        eventSink = null
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result, nsd: NsdManager) {
        when (call.method) {
            "register" -> {
                val name = call.argument<String>("name")!!
                val port = call.argument<Int>("port")!!
                registerService(nsd, name, port)
                result.success(null)
            }
            "unregister" -> {
                unregisterService(nsd)
                result.success(null)
            }
            "startDiscovery" -> {
                startDiscoveryServices(nsd)
                result.success(null)
            }
            "stopDiscovery" -> {
                stopDiscoveryServices(nsd)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun emit(event: Map<String, Any?>) {
        main.post { eventSink?.success(event) }
    }

    private fun registerService(nsd: NsdManager, name: String, port: Int) {
        unregisterService(nsd)
        ownName = name
        val info = NsdServiceInfo().apply {
            serviceName = name
            serviceType = SERVICE_TYPE
            setPort(port)
        }
        val listener = object : NsdManager.RegistrationListener {
            override fun onServiceRegistered(registeredInfo: NsdServiceInfo) {
                // The system may rename the service on conflict.
                ownName = registeredInfo.serviceName
                emit(mapOf("type" to "registered", "name" to registeredInfo.serviceName))
            }

            override fun onRegistrationFailed(arg: NsdServiceInfo, errorCode: Int) {
                emit(mapOf("type" to "error", "where" to "register", "code" to errorCode))
            }

            override fun onServiceUnregistered(arg: NsdServiceInfo) {
                emit(mapOf("type" to "unregistered"))
            }

            override fun onUnregistrationFailed(arg: NsdServiceInfo, errorCode: Int) {
                emit(mapOf("type" to "error", "where" to "unregister", "code" to errorCode))
            }
        }
        registrationListener = listener
        nsd.registerService(info, NsdManager.PROTOCOL_DNS_SD, listener)
    }

    private fun unregisterService(nsd: NsdManager) {
        val listener = registrationListener ?: return
        registrationListener = null
        ownName = null
        try {
            nsd.unregisterService(listener)
        } catch (_: IllegalArgumentException) {
            // Already unregistered or not registered
        }
    }

    private fun startDiscoveryServices(nsd: NsdManager) {
        stopDiscoveryServices(nsd)
        val listener = object : NsdManager.DiscoveryListener {
            override fun onDiscoveryStarted(regType: String) {
                emit(mapOf("type" to "discoveryStarted"))
            }

            override fun onDiscoveryStopped(regType: String) {
                emit(mapOf("type" to "discoveryStopped"))
            }

            override fun onStartDiscoveryFailed(serviceType: String, errorCode: Int) {
                emit(mapOf("type" to "error", "where" to "startDiscovery", "code" to errorCode))
            }

            override fun onStopDiscoveryFailed(serviceType: String, errorCode: Int) {}

            override fun onServiceFound(info: NsdServiceInfo) {
                if (info.serviceName == ownName) return
                emit(mapOf("type" to "found", "name" to info.serviceName))
                main.post {
                    resolveQueue.addLast(info)
                    resolveNext(nsd)
                }
            }

            override fun onServiceLost(info: NsdServiceInfo) {
                emit(mapOf("type" to "lost", "name" to info.serviceName))
            }
        }
        discoveryListener = listener
        nsd.discoverServices(SERVICE_TYPE, NsdManager.PROTOCOL_DNS_SD, listener)
    }

    private fun stopDiscoveryServices(nsd: NsdManager) {
        val listener = discoveryListener ?: return
        discoveryListener = null
        try {
            nsd.stopServiceDiscovery(listener)
        } catch (_: IllegalArgumentException) {
            // Already stopped or not started
        }
        main.post {
            resolveQueue.clear()
            resolving = false
        }
    }

    private fun resolveNext(nsd: NsdManager) {
        if (resolving) return
        val next = resolveQueue.removeFirstOrNull() ?: return
        resolving = true
        try {
            @Suppress("DEPRECATION")
            nsd.resolveService(
                next,
                object : NsdManager.ResolveListener {
                    override fun onResolveFailed(serviceInfo: NsdServiceInfo, errorCode: Int) {
                        emit(
                            mapOf(
                                "type" to "error",
                                "where" to "resolve",
                                "name" to serviceInfo.serviceName,
                                "code" to errorCode,
                            ),
                        )
                        main.post {
                            resolving = false
                            resolveNext(nsd)
                        }
                    }

                    override fun onServiceResolved(serviceInfo: NsdServiceInfo) {
                        emit(
                            mapOf(
                                "type" to "resolved",
                                "name" to serviceInfo.serviceName,
                                "host" to serviceInfo.host?.hostAddress,
                                "port" to serviceInfo.port,
                                "txt" to serviceInfo.attributes.keys.toList(),
                            ),
                        )
                        main.post {
                            resolving = false
                            resolveNext(nsd)
                        }
                    }
                },
            )
        } catch (_: Exception) {
            main.post {
                resolving = false
                resolveNext(nsd)
            }
        }
    }

    private fun unregister() {
        nsdManager?.let { unregisterService(it) }
    }

    private fun stopDiscovery() {
        nsdManager?.let { stopDiscoveryServices(it) }
    }
}

