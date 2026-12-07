package ru.aniparser.aniparser_mobile

import android.app.PictureInPictureParams
import android.app.PictureInPictureUiState
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Message
import android.os.Messenger
import android.os.PowerManager
import android.os.RemoteException
import android.util.Rational
import android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    private val waiting = mutableListOf<MethodChannel.Result>()
    private var bound = false
    private var ready = false
    private lateinit var channel: MethodChannel
    private var pipChannel: MethodChannel? = null
    private var playerScreenChannel: MethodChannel? = null
    private var playerSettingsChannel: MethodChannel? = null
    private var pipAspectRatio: Rational? = null
    private val supportsPip by lazy {
        packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)
    }
    private var serviceBinder: IBinder? = null
    private val connection = object : ServiceConnection {
        override fun onServiceConnected(name: ComponentName, binder: IBinder) {
            serviceBinder = binder
            val reply = Messenger(Handler(Looper.getMainLooper()) { message ->
                if (binder === serviceBinder) {
                    if (message.what == CoreService.READY) {
                        ready = true
                        waiting.forEach { it.success(CoreService.endpoint(this@MainActivity)) }
                        waiting.clear()
                    } else {
                        disconnect()
                    }
                }
                true
            })
            try {
                Messenger(binder).send(Message.obtain().apply { replyTo = reply })
            } catch (_: RemoteException) {
                disconnect()
            }
        }

        override fun onServiceDisconnected(name: ComponentName) {
            serviceBinder = null
            ready = false // Android will reconnect the bound service.
        }

        override fun onNullBinding(name: ComponentName) = disconnect()
        override fun onBindingDied(name: ComponentName) = disconnect()
    }

    private fun disconnect() {
        if (bound) unbindService(connection)
        bound = false
        serviceBinder = null
        ready = false
        waiting.forEach { it.error("ipc", "Сервис ядра недоступен", null) }
        waiting.clear()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        playerScreenChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "aniparser/player_screen")
        playerScreenChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "setKeepScreenOn" -> {
                    if (call.arguments == true) {
                        window.addFlags(FLAG_KEEP_SCREEN_ON)
                    } else {
                        window.clearFlags(FLAG_KEEP_SCREEN_ON)
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        val playerSettings = getSharedPreferences("aniparser_player", Context.MODE_PRIVATE)
        playerSettingsChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "aniparser/player_settings")
        playerSettingsChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "get" -> result.success(mapOf(
                    "autoNext" to playerSettings.getBoolean("auto_next", true),
                    "opening" to playerSettings.getString("opening_skip", "automatic"),
                    "seekSeconds" to playerSettings.getInt("double_tap_seek_seconds", 10),
                ))
                "set" -> {
                    val autoNext = call.argument<Boolean>("autoNext")
                    val opening = call.argument<String>("opening")
                    val seekSeconds = call.argument<Int>("seekSeconds")
                    if (autoNext == null || opening !in listOf("automatic", "manual", "disabled") ||
                        seekSeconds == null || seekSeconds !in listOf(5, 10, 15, 30)
                    ) {
                        result.error("invalid_player_settings", "Unsupported player settings", null)
                    } else {
                        playerSettings.edit()
                            .putBoolean("auto_next", autoNext)
                            .putString("opening_skip", opening)
                            .putInt("double_tap_seek_seconds", seekSeconds)
                            .apply()
                        result.success(null)
                    }
                }
                else -> result.notImplemented()
            }
        }
        pipChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "aniparser/player_pip")
        pipChannel?.setMethodCallHandler { call, result ->
            if (call.method != "setAspectRatio") {
                result.notImplemented()
            } else {
                val ratio = call.arguments as? Double
                pipAspectRatio = ratio?.let {
                    // Android accepts ratios from 1:2.39 through 2.39:1.
                    Rational((it * 10_000).roundToInt().coerceIn(4185, 23_900), 10_000)
                }
                if (supportsPip && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    setPictureInPictureParams(pipParams())
                }
                result.success(null)
            }
        }
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "aniparser/ipc")
        channel.setMethodCallHandler { call, result ->
            if (call.method != "endpoint") {
                result.notImplemented()
            } else if (ready) {
                result.success(CoreService.endpoint(this))
            } else {
                waiting.add(result)
                if (!bound) {
                    bound = bindService(Intent(this, CoreService::class.java), connection, Context.BIND_AUTO_CREATE)
                    if (!bound) disconnect()
                }
            }
        }
    }

    private fun pipParams(): PictureInPictureParams {
        val params = PictureInPictureParams.Builder()
        pipAspectRatio?.let { params.setAspectRatio(it) }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            params.setAutoEnterEnabled(pipAspectRatio != null)
        }
        return params.build()
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S && supportsPip &&
            pipAspectRatio != null && !isInPictureInPictureMode &&
            getSystemService(PowerManager::class.java).isInteractive
        ) {
            enterPictureInPictureMode(pipParams())
        }
    }

    override fun onPictureInPictureUiStateChanged(pipState: PictureInPictureUiState) {
        super.onPictureInPictureUiStateChanged(pipState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.VANILLA_ICE_CREAM && pipState.isTransitioningToPip) {
            pipChannel?.invokeMethod("modeChanged", true)
        }
    }

    override fun onPictureInPictureModeChanged(inPip: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(inPip, newConfig)
        pipChannel?.invokeMethod("modeChanged", inPip)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        playerScreenChannel?.setMethodCallHandler(null)
        playerScreenChannel = null
        window.clearFlags(FLAG_KEEP_SCREEN_ON)
        playerSettingsChannel?.setMethodCallHandler(null)
        playerSettingsChannel = null
        pipChannel?.setMethodCallHandler(null)
        pipChannel = null
        channel.setMethodCallHandler(null)
        disconnect()
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
