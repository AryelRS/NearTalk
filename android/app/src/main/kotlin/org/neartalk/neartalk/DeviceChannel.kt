// SPDX-License-Identifier: GPL-3.0-or-later

package org.neartalk.neartalk

import android.app.Activity
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.net.Inet4Address
import java.net.NetworkInterface

/**
 * Device facts Dart cannot read on its own: the IPv4 networks of the Wi-Fi and
 * hotspot interfaces with their prefix length (protocol v1 §4.3, §7.1), and
 * FLAG_SECURE for the screen that shows the pairing QR (ADR-0006 C3).
 */
object DeviceChannel {
    private const val CHANNEL = "org.neartalk/device"

    // Wi-Fi client (wlan0) and hotspot host (wlan1, ap0, swlan0), seen in F0.2/F0.3.
    private val WIFI = Regex("^(wlan|ap|swlan)\\d*$")

    fun register(messenger: BinaryMessenger, activity: Activity) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "localNetworks" -> result.success(localNetworks())
                "setSecure" -> {
                    if (call.arguments as Boolean) {
                        activity.window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    } else {
                        activity.window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun localNetworks(): List<Map<String, Any>> =
        NetworkInterface.getNetworkInterfaces()?.toList().orEmpty()
            .filter { it.isUp && !it.isLoopback && WIFI.matches(it.name) }
            .flatMap { nif ->
                nif.interfaceAddresses
                    .filter { it.address is Inet4Address }
                    .map {
                        mapOf(
                            "interface" to nif.name,
                            "address" to it.address.hostAddress!!,
                            "prefixLength" to it.networkPrefixLength.toInt(),
                        )
                    }
            }
}
