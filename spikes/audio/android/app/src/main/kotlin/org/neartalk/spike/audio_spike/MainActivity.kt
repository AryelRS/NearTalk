// SPDX-License-Identifier: GPL-3.0-or-later
// F0.3 spike (ADR-0008, ADR-0009): launch arguments, audio focus and the
// platform-channel half of the Dart<->native boundary benchmark.
// Throwaway code, not product code.

package org.neartalk.spike.audio_spike

import android.Manifest
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.BasicMessageChannel
import io.flutter.plugin.common.BinaryCodec
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer
import java.nio.ByteOrder

class MainActivity : FlutterActivity() {
    private val main = Handler(Looper.getMainLooper())
    private var focusRequest: AudioFocusRequest? = null
    private val focusChanges = mutableListOf<Int>()
    private var benchThread: HandlerThread? = null
    private var micResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Unattended runs: `am start` wakes the screen, shows the app over the
        // lock screen and keeps it on (docs/testing.md §7.1).
        setShowWhenLocked(true)
        setTurnScreenOn(true)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        val audio = getSystemService(AudioManager::class.java)
        val bench = BasicMessageChannel(messenger, "spike/bench", BinaryCodec.INSTANCE)

        MethodChannel(messenger, "spike/audio").setMethodCallHandler { call, result ->
            when (call.method) {
                "args" -> result.success(launchArgs())
                "ensureMic" -> {
                    // MIUI refuses `pm grant` and `install -g`: ask once on screen.
                    if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
                        PackageManager.PERMISSION_GRANTED
                    ) {
                        result.success(true)
                    } else {
                        micResult = result
                        requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), 1)
                    }
                }
                "requestFocus" -> {
                    val attrs = AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build()
                    val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
                        .setAudioAttributes(attrs)
                        .setOnAudioFocusChangeListener { focusChanges.add(it) }
                        .build()
                    focusChanges.clear()
                    focusRequest = request
                    result.success(
                        mapOf(
                            "granted" to (audio.requestAudioFocus(request) ==
                                AudioManager.AUDIOFOCUS_REQUEST_GRANTED),
                            // 2 = IN_CALL, 3 = IN_COMMUNICATION: another call is active.
                            "mode" to audio.mode,
                        ),
                    )
                }
                "abandonFocus" -> {
                    focusRequest?.let { audio.abandonAudioFocusRequest(it) }
                    focusRequest = null
                    result.success(focusChanges.toList())
                }
                "startChannelBench" -> {
                    // A native thread hands 64-byte "frames" to Dart every 20 ms
                    // through the main thread, as Kotlin-captured audio would.
                    val thread = HandlerThread("bench").also { it.start() }
                    benchThread = thread
                    val handler = Handler(thread.looper)
                    val tick = object : Runnable {
                        override fun run() {
                            val sent = System.nanoTime() // CLOCK_MONOTONIC, like nt_now_ns()
                            main.post {
                                val frame = ByteBuffer.allocateDirect(64).order(ByteOrder.nativeOrder())
                                // The embedding sends `position()` bytes.
                                frame.putLong(sent).position(frame.capacity())
                                bench.send(frame)
                            }
                            handler.postDelayed(this, 20)
                        }
                    }
                    handler.post(tick)
                    result.success(null)
                }
                "stopChannelBench" -> {
                    benchThread?.quitSafely()
                    benchThread = null
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        micResult?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
        micResult = null
    }

    private fun launchArgs(): Map<String, Any?> {
        val extras = intent.extras
        val args = mutableMapOf<String, Any?>()
        extras?.keySet()?.forEach { key ->
            @Suppress("DEPRECATION")
            args[key] = extras.get(key)?.toString()
        }
        args["dataDir"] = applicationInfo.dataDir
        args["manufacturer"] = Build.MANUFACTURER
        args["model"] = Build.MODEL
        args["release"] = Build.VERSION.RELEASE
        args["sdk"] = Build.VERSION.SDK_INT.toString()
        return args
    }
}
