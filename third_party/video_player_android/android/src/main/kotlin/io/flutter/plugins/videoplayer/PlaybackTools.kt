package io.flutter.plugins.videoplayer

import android.content.Context
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.LongSparseArray
import androidx.media3.common.MediaItem
import androidx.media3.common.util.UnstableApi
import androidx.media3.database.StandaloneDatabaseProvider
import androidx.media3.datasource.*
import androidx.media3.datasource.cache.CacheDataSource
import androidx.media3.datasource.cache.LeastRecentlyUsedCacheEvictor
import androidx.media3.datasource.cache.SimpleCache
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.exoplayer.source.preload.DefaultPreloadManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.atomic.AtomicLong

@androidx.annotation.OptIn(UnstableApi::class)
internal object EpisodeCache {
  private var cache: SimpleCache? = null

  @Synchronized
  fun factory(context: Context, upstream: DataSource.Factory, write: Boolean): DataSource.Factory {
    return runCatching {
      val store = cache ?: SimpleCache(File(context.cacheDir, "episode-preroll"),
          LeastRecentlyUsedCacheEvictor(48L * 1024 * 1024),
          StandaloneDatabaseProvider(context.applicationContext)).also { cache = it }
      CacheDataSource.Factory().setCache(store).setUpstreamDataSourceFactory(upstream)
          .setFlags(CacheDataSource.FLAG_IGNORE_CACHE_ON_ERROR).apply {
            if (!write) setCacheWriteDataSinkFactory(null)
          }
    }.getOrDefault(upstream)
  }
}

internal class NetworkRate : TransferListener {
  private val bytes = AtomicLong()
  private var last = SystemClock.elapsedRealtime()
  private var rate = 0L
  fun sample(): Long {
    val now = SystemClock.elapsedRealtime()
    if (now - last >= 500) {
      rate = bytes.getAndSet(0) * 1000 / (now - last)
      last = now
    }
    return rate
  }
  override fun onBytesTransferred(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean, bytesTransferred: Int) {
    if (isNetwork) bytes.addAndGet(bytesTransferred.toLong())
  }
  override fun onTransferInitializing(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean) {}
  override fun onTransferStart(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean) {}
  override fun onTransferEnd(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean) {}
}

@androidx.annotation.OptIn(UnstableApi::class)
internal class PlaybackTools(private val context: Context, messenger: BinaryMessenger,
                            private val players: LongSparseArray<VideoPlayer>) {
  private val channel = MethodChannel(messenger, "aniparser/playback_tools")
  private val main = Handler(Looper.getMainLooper())
  private var preload: DefaultPreloadManager? = null
  private val stop = Runnable { cancelPreload() }

  init {
    channel.setMethodCallHandler { call, result ->
      val uri = call.argument<String>("uri")
      val player = (0 until players.size()).map { players.valueAt(it) }.lastOrNull {
        it.exoPlayer.currentMediaItem?.localConfiguration?.uri?.toString() == uri
      }
      if (uri == null || player == null) {
        result.success(null)
        return@setMethodCallHandler
      }
      val exo = player.exoPlayer
      when (call.method) {
        "stats" -> {
          val format = exo.videoFormat
          result.success(mapOf("rate" to player.networkRate?.sample(),
              "buffer" to exo.totalBufferedDuration, "codec" to (format?.codecs ?: format?.sampleMimeType),
              "fps" to format?.frameRate?.toDouble(), "bitrate" to format?.bitrate,
              "width" to format?.width, "height" to format?.height,
              "dropped" to exo.videoDecoderCounters?.droppedBufferCount))
        }
        "preload" -> {
          val url = call.argument<String>("url")
          val ms = call.argument<Number>("ms")?.toLong() ?: 0L
          if (url != null && Uri.parse(url).scheme in listOf("https", "http")) {
            runCatching { warm(url, ms) }.onFailure { cancelPreload() }
          }
          result.success(null)
        }
        "cancel" -> { cancelPreload(); result.success(null) }
        else -> result.notImplemented()
      }
    }
  }

  private fun warm(url: String, ms: Long) {
    cancelPreload()
    val upstream = DefaultHttpDataSource.Factory().setAllowCrossProtocolRedirects(true)
    val factory = EpisodeCache.factory(context, upstream, true)
    val manager = DefaultPreloadManager.Builder(context) { _: Int ->
      DefaultPreloadManager.PreloadStatus.specifiedRangeLoaded(ms, 6000L)
    }.setMediaSourceFactory(DefaultMediaSourceFactory(context).setDataSourceFactory(factory)).build()
    preload = manager
    manager.add(MediaItem.fromUri(url), 0)
    manager.invalidate()
    main.postDelayed(stop, 20000)
  }

  fun cancelPreload() {
    main.removeCallbacks(stop)
    preload?.release()
    preload = null
  }

  fun close() {
    cancelPreload()
    channel.setMethodCallHandler(null)
  }
}
