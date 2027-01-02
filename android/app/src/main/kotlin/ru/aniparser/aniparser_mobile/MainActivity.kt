package ru.aniparser.aniparser_mobile

import ru.aniparser.core.Policy

import android.app.PictureInPictureParams
import android.app.PictureInPictureUiState
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.net.Uri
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
    // Android may restore the launcher activity and deliver a second intent
    // before Dart has installed its navigation handler.
    private var firstFrame = false
    private var pendingRoute: String? = null

    private fun alertRoute(intent: Intent): String? {
        val uri = intent.data ?: return null
        if (uri.scheme != "app" || uri.host != "aniparser") return null
        if (uri.path == "/profile") {
            val id = uri.getQueryParameter("id") ?: return null
            return if (Regex("[a-f0-9]{32}").matches(id)) "/profile?id=$id" else null
        }
        if (uri.path == "/list") {
            val key = uri.getQueryParameter("key") ?: return null
            return if (Regex("[A-Z2-7]{26}([.][A-Z2-7]{26})?").matches(key)) "/list?key=$key" else null
        }
        return uri.path?.takeIf { it == "/notifications" || it.matches(Regex("/anime/[0-9]+")) }
    }

    override fun getInitialRoute(): String? =
        alertRoute(intent) ?: super.getInitialRoute()

    override fun onNewIntent(intent: Intent) {
        if (!firstFrame && alertRoute(intent) != null) {
            pendingRoute = alertRoute(intent)
            super.onNewIntent(Intent(intent).setData(null))
        } else {
            super.onNewIntent(intent)
        }
    }

    override fun onFlutterUiDisplayed() {
        super.onFlutterUiDisplayed()
        firstFrame = true
        pendingRoute?.let { route ->
            pendingRoute = null
            flutterEngine?.navigationChannel?.pushRoute(route)
        }
    }

    private var signedIn = false
    private fun requestNotifications() {
        if (Build.VERSION.SDK_INT < 33 || checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED) return
        val prefs = getPreferences(MODE_PRIVATE)
        if (!prefs.getBoolean("askedNotifications", false)) {
            prefs.edit().putBoolean("askedNotifications", true).apply()
            requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), 71)
        }
    }

    private fun updateAlerts() {
        FriendAlerts.configure(applicationContext, signedIn)
        if (signedIn) FriendAlerts.refresh(applicationContext)
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, permissions, results)
        if (code == 71 && signedIn) updateAlerts()
    }

    private var avatarResult: MethodChannel.Result? = null
    private var oauthResult: MethodChannel.Result? = null
    private var authCaptcha: AuthCaptcha? = null
    internal fun finishOAuth(uri: android.net.Uri): Boolean {
        val result = oauthResult ?: return false
        oauthResult = null
        val code = uri.getQueryParameter("code")
        val state = uri.getQueryParameter("state")
        result.success(if (code != null && state != null) mapOf("code" to code, "state" to state) else null)
        return true
    }
    private val waiting = mutableListOf<MethodChannel.Result>()
    private var bound = false
    private var ready = false
    private lateinit var channel: MethodChannel
    private lateinit var frames: MethodChannel
    private var offlineMode: OfflineMode? = null
    private var videoExport: VideoExport? = null
    private var pipChannel: MethodChannel? = null
    private var playerScreenChannel: MethodChannel? = null
    private var playerSettingsChannel: MethodChannel? = null
    private var updateChannel: MethodChannel? = null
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
                        EpisodeAlerts.configure(applicationContext)
                        waiting.forEach { it.success("embedded") }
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
        val updatePrefs = getSharedPreferences("aniparser_updates", Context.MODE_PRIVATE)
        val releaseTag = Regex("v(0|[1-9][0-9]{0,5})[.](0|[1-9][0-9]{0,5})[.](0|[1-9][0-9]{0,5})")
        updateChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "aniparser/updates")
        updateChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "state" -> result.success(mapOf(
                    "version" to packageManager.getPackageInfo(packageName, 0).versionName,
                    "abis" to Build.SUPPORTED_ABIS.toList(),
                    "dismissed" to updatePrefs.getString("dismissed", null),
                ))
                "dismiss", "openRelease" -> {
                    val tag = call.arguments as? String
                    if (tag == null || !releaseTag.matches(tag)) {
                        result.error("release", null, null)
                    } else if (call.method == "dismiss") {
                        updatePrefs.edit().putString("dismissed", tag).apply()
                        result.success(null)
                    } else {
                        try {
                            // Always construct a URL for this repository. Do not
                            // navigate to arbitrary URLs supplied by a release.
                            val url = Uri.parse("https://github.com/Sinedka/aniparser-mobile/releases/tag/$tag")
                            startActivity(Intent(Intent.ACTION_VIEW, url).addCategory(Intent.CATEGORY_BROWSABLE))
                            result.success(null)
                        } catch (_: RuntimeException) {
                            result.error("browser", null, null)
                        }
                    }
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
        frames = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "aniparser/core")
        frames.setMethodCallHandler { call, result ->
            if (call.method != "send") return@setMethodCallHandler result.notImplemented()
            try {
                CoreService.session().sendFrame(frames, call.arguments as String, result)
            } catch (_: Exception) {
                result.error("ipc", "Сервис ядра недоступен", null)
            }
        }
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "aniparser/ipc")
        channel.setMethodCallHandler { call, result ->
            if (call.method == "friendAlerts") {
                signedIn = call.arguments == true
                if (signedIn) requestNotifications()
                updateAlerts()
                result.success(null)
            } else if (call.method == "episodeAlerts" || call.method == "saveEpisodeAlert") {
                val data = if (call.method == "saveEpisodeAlert")
                    org.json.JSONObject(call.arguments as String) else null
                EpisodeAlerts.configure(applicationContext, data) { response ->
                    runOnUiThread {
                        if (response.isFailure) result.error("episodes", "Ошибка подписок", null)
                        else if (data == null) result.success(response.getOrThrow())
                        else if (data.getBoolean("enabled") && !EpisodeAlerts.enabled(this)) {
                            val ask = !getPreferences(MODE_PRIVATE).getBoolean("askedNotifications", false) &&
                                Build.VERSION.SDK_INT >= 33 &&
                                checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                            if (ask) requestNotifications()
                            result.success(ask)
                        } else result.success(true)
                    }
                }
            } else if (call.method == "friendAlertSettings" || call.method == "episodeAlertSettings") {
                val episodes = call.method == "episodeAlertSettings"
                if (episodes) EpisodeAlerts.enabled(this) else FriendAlerts.enabled(this)
                val settings = if (getSystemService(android.app.NotificationManager::class.java).areNotificationsEnabled())
                    Intent(android.provider.Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                        .putExtra(android.provider.Settings.EXTRA_CHANNEL_ID, if (episodes) EpisodeAlerts.CHANNEL else "friends")
                else Intent(android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                settings.putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, packageName)
                runCatching { startActivity(settings) }.fold({ result.success(null) },
                    { result.error("settings", null, null) })
            } else if (call.method == "shareProfileLink" || call.method == "shareListLink") {
                val url = call.arguments as? String
                val list = call.method == "shareListLink"
                val pattern = if (list) "https://sync[.]aniparser[.]site/list/#[A-Z2-7]{26}([.][A-Z2-7]{26})?"
                    else "https://aniparser[.]site/profile/#[a-f0-9]{32}"
                if (url == null || !Regex(pattern).matches(url)) {
                    return@setMethodCallHandler result.error("link", null, null)
                }
                try {
                    val share = Intent(Intent.ACTION_SEND).apply {
                        type = "text/plain"
                        putExtra(Intent.EXTRA_TEXT, url)
                    }
                    startActivity(Intent.createChooser(share, if (list) "Поделиться подборкой" else "Поделиться профилем"))
                    result.success(null)
                } catch (_: RuntimeException) {
                    result.error("share", null, null)
                }
            } else if (call.method == "pickAvatar") {
                if (avatarResult != null) return@setMethodCallHandler result.error("busy", null, null)
                avatarResult = result
                try {
                    startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "image/*"
                    }, 891)
                } catch (_: RuntimeException) {
                    avatarResult = null
                    result.error("picker", null, null)
                }
            } else if (call.method == "solveCaptcha") {
                val captcha = authCaptcha ?: AuthCaptcha(this).also { authCaptcha = it }
                captcha.show(result)
            } else if (call.method == "openOAuth") {
                val url = android.net.Uri.parse(call.arguments as String)
                if (url.scheme != "https" || url.host !in setOf("accounts.google.com", "github.com")) {
                    return@setMethodCallHandler result.error("provider", null, null)
                }
                oauthResult?.success(null)
                oauthResult = result
                try {
                    OAuthCallback.owner = java.lang.ref.WeakReference(this)
                    startActivity(Intent(Intent.ACTION_VIEW, url).addCategory(Intent.CATEGORY_BROWSABLE))
                } catch (_: RuntimeException) {
                    oauthResult = null
                    result.error("browser", null, null)
                }
            } else if (call.method == "coreLogs" || call.method == "clearCoreLogs") {
                readCoreLogs(result, clear = call.method == "clearCoreLogs")
            } else if (call.method == "startDownloads") {
                try {
                    startForegroundService(Intent(this, CoreService::class.java))
                    result.success(null)
                } catch (e: RuntimeException) {
                    result.error("downloads", "Не удалось запустить загрузку. ${e.message}", null)
                    return@setMethodCallHandler
                }
                if (call.arguments == true) requestNotifications()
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
                if (CoreService.isReady()) result.success("embedded")
                else result.error("ipc", "Восстанавливается связь с ядром", null)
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

    override fun onResume() {
        super.onResume()
        if (signedIn && ready) updateAlerts()
        // A browser back gesture can return without a callback.
        val pending = oauthResult ?: return
        Handler(Looper.getMainLooper()).postDelayed({
            if (oauthResult === pending && hasWindowFocus()) {
                oauthResult = null
                pending.success(null)
            }
        }, 700)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == 891) {
            val result = avatarResult ?: return
            avatarResult = null
            val uri = data?.data
            if (resultCode != RESULT_OK || uri == null) return result.success(null)
            Thread {
                try {
                    val source = android.graphics.ImageDecoder.createSource(contentResolver, uri)
                    val bitmap = android.graphics.ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
                        decoder.allocator = android.graphics.ImageDecoder.ALLOCATOR_SOFTWARE
                        decoder.setTargetSampleSize(Policy.avatar(info.size.width, info.size.height).getInt("sample"))
                    }
                    val plan = Policy.avatar(bitmap.width, bitmap.height)
                    val side = plan.getInt("side")
                    val size = plan.getInt("size")
                    val crop = android.graphics.Bitmap.createBitmap(bitmap, plan.getInt("x"),
                        plan.getInt("y"), side, side)
                    val square = android.graphics.Bitmap.createScaledBitmap(crop, size, size, true)
                    val out = java.io.ByteArrayOutputStream()
                    check(square.compress(android.graphics.Bitmap.CompressFormat.JPEG, plan.getInt("jpeg"), out))
                    val encoded = android.util.Base64.encodeToString(out.toByteArray(), android.util.Base64.NO_WRAP)
                    runOnUiThread { result.success(encoded) }
                } catch (_: Exception) {
                    runOnUiThread { result.error("image", null, null) }
                }
            }.start()
        } else if (requestCode == VideoExport.REQUEST) {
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
        if (OAuthCallback.owner.get() === this) OAuthCallback.owner.clear()
        oauthResult = null
        authCaptcha?.close()
        authCaptcha = null
        offlineMode?.close()
        offlineMode = null
        videoExport?.close()
        videoExport = null
        playerScreenChannel?.setMethodCallHandler(null)
        playerScreenChannel = null
        window.clearFlags(FLAG_KEEP_SCREEN_ON)
        playerSettingsChannel?.setMethodCallHandler(null)
        playerSettingsChannel = null
        updateChannel?.setMethodCallHandler(null)
        updateChannel = null
        pipChannel?.setMethodCallHandler(null)
        pipChannel = null
        frames.setMethodCallHandler(null)
        runCatching { CoreService.session().detach(frames) }
        channel.setMethodCallHandler(null)
        disconnect()
        super.cleanUpFlutterEngine(flutterEngine)
    }
}

// Keep authorization URLs out of Flutter route handling and navigation logs.
class OAuthCallback : android.app.Activity() {
    companion object {
        var owner = java.lang.ref.WeakReference<MainActivity>(null)
    }

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        val uri = intent.data
        if (uri?.scheme == "aniparser-auth" && uri.host == "callback" && uri.isHierarchical) {
            val target = Intent(this, MainActivity::class.java).addFlags(
                Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            resumeOAuth(owner.get()?.let { activity -> { activity.finishOAuth(uri) } }) {
                // A new process has no state/PKCE verifier. Never forward the
                // old code or repeat a destructive operation automatically.
                target.action = Intent.ACTION_VIEW
                target.data = android.net.Uri.parse("app://aniparser/account")
                android.widget.Toast.makeText(applicationContext,
                    "Подтверждение прервано. Повторите действие в аккаунте.",
                    android.widget.Toast.LENGTH_LONG).show()
            }
            startActivity(target)
        }
        finish()
    }
}
