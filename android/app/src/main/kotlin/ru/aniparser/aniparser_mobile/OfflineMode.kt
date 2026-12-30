package ru.aniparser.aniparser_mobile

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

class OfflineMode(context: Context, messenger: BinaryMessenger) {
    private val manager = context.getSystemService(ConnectivityManager::class.java)
    private val prefs = context.getSharedPreferences("offline_mode", Context.MODE_PRIVATE)
    private val channel = MethodChannel(messenger, "aniparser/offline")
    private val main = Handler(Looper.getMainLooper())
    private var listening = false
    private var started = false
    private val publish = Runnable {
        if (started) channel.invokeMethod("connection", connected())
    }

    private fun connected(): Boolean = try {
        val caps = manager.getNetworkCapabilities(manager.activeNetwork)
        caps?.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) == true
    } catch (_: SecurityException) {
        true // Keep manual mode usable when the network state is unavailable.
    }

    private val callback = object : ConnectivityManager.NetworkCallback() {
        // A handoff between Wi-Fi and mobile data must not replace the current page.
        private fun refresh() {
            main.removeCallbacks(publish)
            main.postDelayed(publish, 1200)
        }
        override fun onAvailable(network: Network) = refresh()
        override fun onLost(network: Network) = refresh()
        override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) = refresh()
    }

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "status" -> {
                    started = true
                    if (!listening) {
                        listening = runCatching {
                            manager.registerDefaultNetworkCallback(callback, main)
                        }.isSuccess
                    }
                    result.success(mapOf("online" to connected(), "manual" to prefs.getBoolean("manual", false)))
                }
                "manual" -> {
                    prefs.edit().putBoolean("manual", call.arguments == true).apply()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun close() {
        started = false
        if (listening) manager.unregisterNetworkCallback(callback)
        main.removeCallbacks(publish)
        channel.setMethodCallHandler(null)
    }
}
