package io.flutter.plugins.videoplayer

import android.content.Context
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.DefaultLoadControl
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

internal object ForwardBuffer {
  private const val DEFAULT_SECONDS = 50
  private const val MAX_SECONDS = 120
  private const val STEP_SECONDS = 10
  private const val KEY = "forward_buffer_seconds"

  private fun preferences(context: Context) =
      context.getSharedPreferences("aniparser_player", Context.MODE_PRIVATE)

  private fun seconds(context: Context): Int =
      preferences(context).getInt(KEY, DEFAULT_SECONDS).coerceIn(DEFAULT_SECONDS, MAX_SECONDS)

  fun bind(context: Context, messenger: BinaryMessenger): MethodChannel =
      MethodChannel(messenger, "aniparser/player_buffer").apply {
        setMethodCallHandler { call, result ->
          when (call.method) {
            "get" -> result.success(seconds(context))
            "set" -> {
              val seconds = call.arguments as? Int
              if (seconds == null || seconds !in DEFAULT_SECONDS..MAX_SECONDS ||
                  seconds % STEP_SECONDS != 0) {
                result.error("invalid_buffer", "Unsupported forward buffer length", null)
              } else {
                preferences(context).edit().putInt(KEY, seconds).apply()
                result.success(null)
              }
            }
            else -> result.notImplemented()
          }
        }
      }

  @androidx.annotation.OptIn(UnstableApi::class)
  fun loadControl(context: Context, options: VideoPlayerOptions): DefaultLoadControl? {
    val maxBufferSeconds = seconds(context)
    val backBufferMs = options.backBufferDurationMs ?: 0
    require(backBufferMs >= 0) { "backBufferDurationMs must be at least 0" }
    if (maxBufferSeconds == DEFAULT_SECONDS && backBufferMs == 0L) return null

    val builder = DefaultLoadControl.Builder()
    if (maxBufferSeconds > DEFAULT_SECONDS) {
      builder.setBufferDurationsMsForStreaming(
          DefaultLoadControl.DEFAULT_MIN_BUFFER_MS,
          maxBufferSeconds * 1_000,
          DefaultLoadControl.DEFAULT_BUFFER_FOR_PLAYBACK_MS,
          DefaultLoadControl.DEFAULT_BUFFER_FOR_PLAYBACK_AFTER_REBUFFER_MS)
    }
    if (backBufferMs > 0) {
      builder.setBackBuffer(backBufferMs.coerceAtMost(Int.MAX_VALUE.toLong()).toInt(), true)
    }
    return builder.build()
  }
}
