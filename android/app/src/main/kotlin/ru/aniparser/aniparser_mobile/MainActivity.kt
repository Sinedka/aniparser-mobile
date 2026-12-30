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
import java.io.File
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    private val waiting = mutableListOf<MethodChannel.Result>()
    private var bound = false
    private var ready = false
    private lateinit var channel: MethodChannel
    private var offlineMode: OfflineMode? = null
    private var videoExport: VideoExport? = null
    private var pipChannel: MethodChannel? = null
    private var playerScreenChannel: MethodChannel? = null
    private var playerSettingsChannel: MethodChannel? = null
    private var pipAspectRatio: Rational? = null
    private val supportsPip by lazy {
        packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)
    }
    private var serviceBinder: IBinder? = null
    private var startupFailureLogs: String? = null
    private val connection = object : ServiceConnection {
        override fun onServiceConnected(name: ComponentName, binder: IBinder) {
            serviceBinder = binder
            val reply = Messenger(Handler(Looper.getMainLooper()) { message ->
                if (binder === serviceBinder) {
                    if (message.what == CoreService.READY) {
                        startupFailureLogs = null
                        ready = true
                        waiting.forEach { it.success(CoreService.endpoint(this@MainActivity)) }
                        waiting.clear()
                    } else {
                        startupFailureLogs = message.data.getString(CoreService.LOGS)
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
        offlineMode = OfflineMode(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        videoExport = VideoExport(this, flutterEngine.dartExecutor.binaryMessenger)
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
            if (call.method != "get") {
                result.notImplemented()
            } else {
                val legacySettings = playerSettings.all
                result.success(buildMap {
                    legacySettings["auto_next"]?.let { put("autoNext", it) }
                    legacySettings["opening_skip"]?.let { put("opening", it) }
                    legacySettings["double_tap_seek_seconds"]?.let { put("seekSeconds", it) }
                }.takeIf { it.isNotEmpty() })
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
            if (call.method == "coreLogs" || call.method == "clearCoreLogs") {
                readCoreLogs(result, clear = call.method == "clearCoreLogs")
            } else if (call.method == "startDownloads") {
                try {
                    startForegroundService(Intent(this, CoreService::class.java))
                    result.success(null)
                } catch (e: RuntimeException) {
                    result.error("downloads", "Не удалось запустить загрузку. ${e.message}", null)
                    return@setMethodCallHandler
                }
                if (Build.VERSION.SDK_INT >= 33 && call.arguments == true &&
                    checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                ) {
                    val prefs = getPreferences(MODE_PRIVATE)
                    if (!prefs.getBoolean("askedNotifications", false)) {
                        prefs.edit().putBoolean("askedNotifications", true).apply()
                        requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), 71)
                    }
                }
            } else if (call.method == "downloadStorage") {
                val disk = android.os.StatFs(filesDir.path)
                result.success(mapOf(
                    "free" to disk.availableBytes, "total" to disk.totalBytes,
                    "version" to packageManager.getPackageInfo(packageName, 0).versionName, "sdk" to Build.VERSION.SDK_INT,
                ))
            } else if (call.method == "downloadIndex") {
                result.success(File(filesDir, "mobile-downloads.json").absolutePath)
            } else if (call.method != "endpoint") {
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

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == VideoExport.REQUEST) {
            videoExport?.picked(resultCode, data)
        } else {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    private fun readCoreLogs(result: MethodChannel.Result, clear: Boolean) {
        val binder = serviceBinder
        if (binder == null) {
            if (clear) startupFailureLogs = startupFailureLogs?.let { "" }
            result.success(startupFailureLogs)
            return
        }
        val reply = Messenger(Handler(Looper.getMainLooper()) { message ->
            result.success(message.data.getString(CoreService.LOGS))
            true
        })
        try {
            Messenger(binder).send(Message.obtain().apply {
                what = if (clear) CoreService.CLEAR_LOGS else CoreService.READ_LOGS
                replyTo = reply
            })
        } catch (_: RemoteException) {
            result.error("ipc", "Сервис ядра недоступен", null)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        offlineMode?.close()
        offlineMode = null
        videoExport?.close()
        videoExport = null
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
