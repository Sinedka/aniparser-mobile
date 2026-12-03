package ru.aniparser.aniparser_mobile

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Message
import android.os.Messenger
import android.os.RemoteException
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val waiting = mutableListOf<MethodChannel.Result>()
    private var bound = false
    private var ready = false
    private lateinit var channel: MethodChannel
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

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel.setMethodCallHandler(null)
        disconnect()
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
