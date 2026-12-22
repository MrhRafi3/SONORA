package com.mrhrafi3.sonora.widget

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Handler
import android.os.Looper
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors
import kotlin.math.min

data class WidgetPlaybackSnapshot(
    val title: String,
    val artist: String,
    val isPlaying: Boolean,
    val hasTrack: Boolean,
    val artworkKey: String,
    val artworkCachePath: String,
)

object SonoraWidgetStore {
    private const val PREFS_NAME = "sonora_home_widget_prefs"
    private const val KEY_TITLE = "title"
    private const val KEY_ARTIST = "artist"
    private const val KEY_IS_PLAYING = "is_playing"
    private const val KEY_HAS_TRACK = "has_track"
    private const val KEY_ARTWORK_KEY = "artwork_key"
    private const val KEY_ARTWORK_CACHE_PATH = "artwork_cache_path"

    private const val TARGET_ARTWORK_PX = 360

    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var latestArtworkKey: String = ""

    fun read(context: Context): WidgetPlaybackSnapshot {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        return WidgetPlaybackSnapshot(
            title = prefs.getString(KEY_TITLE, "SONORA") ?: "SONORA",
            artist = prefs.getString(KEY_ARTIST, "Tap to play music") ?: "Tap to play music",
            isPlaying = prefs.getBoolean(KEY_IS_PLAYING, false),
            hasTrack = prefs.getBoolean(KEY_HAS_TRACK, false),
            artworkKey = prefs.getString(KEY_ARTWORK_KEY, "") ?: "",
            artworkCachePath = prefs.getString(KEY_ARTWORK_CACHE_PATH, "") ?: "",
        )
    }

    fun hasTrack(context: Context): Boolean {
        return context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getBoolean(KEY_HAS_TRACK, false)
    }

    fun saveAndPrepareArtwork(
        context: Context,
        title: String,
        artist: String,
        isPlaying: Boolean,
        hasTrack: Boolean,
        artworkPath: String?,
        artworkUrl: String?,
        onArtworkUpdated: () -> Unit,
    ) {
        val appContext = context.applicationContext
        val prefs = appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

        val localPath = artworkPath?.trim().takeIf { !it.isNullOrEmpty() }
        val remoteUrl = artworkUrl?.trim().takeIf {
            !it.isNullOrEmpty() && it.startsWith("https://", ignoreCase = true)
        }
        val artworkKey = localPath ?: remoteUrl ?: ""
        latestArtworkKey = artworkKey

        val previousKey = prefs.getString(KEY_ARTWORK_KEY, "") ?: ""
        val previousCachePath = prefs.getString(KEY_ARTWORK_CACHE_PATH, "") ?: ""
        val cacheFile = File(File(appContext.cacheDir, "widget_art"), "current_art.jpg")
        val cacheValid = artworkKey.isNotEmpty() &&
            artworkKey == previousKey &&
            previousCachePath == cacheFile.absolutePath &&
            cacheFile.exists() &&
            cacheFile.length() > 0L

        val editor = prefs.edit()
            .putString(KEY_TITLE, title.ifBlank { "SONORA" })
            .putString(KEY_ARTIST, artist.ifBlank { "SONORA" })
            .putBoolean(KEY_IS_PLAYING, isPlaying)
            .putBoolean(KEY_HAS_TRACK, hasTrack)

        if (artworkKey.isEmpty()) {
            editor.putString(KEY_ARTWORK_KEY, "")
            editor.putString(KEY_ARTWORK_CACHE_PATH, "")
            editor.apply()
            if (cacheFile.exists()) {
                cacheFile.delete()
            }
            return
        }

        if (cacheValid) {
            editor.apply()
            return
        }

        // Clear stale path until the new artwork finishes preparing so wrong art never flashes.
        editor.putString(KEY_ARTWORK_KEY, artworkKey)
        editor.putString(KEY_ARTWORK_CACHE_PATH, "")
        editor.apply()

        executor.execute {
            val bitmap = try {
                when {
                    localPath != null -> decodeSampledFile(localPath)
                    remoteUrl != null -> downloadSampledBitmap(remoteUrl)
                    else -> null
                }
            } catch (_: Exception) {
                null
            }

            if (latestArtworkKey != artworkKey) {
                bitmap?.recycle()
                return@execute
            }

            if (bitmap != null) {
                val cropped = centerCropSquare(bitmap, TARGET_ARTWORK_PX)
                if (cropped !== bitmap) {
                    bitmap.recycle()
                }
                val savedPath = writeJpegCache(cacheFile, cropped)
                cropped.recycle()

                if (savedPath != null && latestArtworkKey == artworkKey) {
                    prefs.edit()
                        .putString(KEY_ARTWORK_KEY, artworkKey)
                        .putString(KEY_ARTWORK_CACHE_PATH, savedPath)
                        .apply()
                    mainHandler.post(onArtworkUpdated)
                }
            }
        }
    }

    fun loadCachedBitmap(snapshot: WidgetPlaybackSnapshot): Bitmap? {
        val path = snapshot.artworkCachePath
        if (path.isBlank()) return null
        val file = File(path)
        if (!file.exists() || file.length() == 0L) return null
        return try {
            BitmapFactory.decodeFile(path)
        } catch (_: Exception) {
            null
        }
    }

    private fun decodeSampledFile(path: String): Bitmap? {
        val file = File(path)
        if (!file.exists() || !file.isFile) return null
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null

        val opts = BitmapFactory.Options().apply {
            inSampleSize = calculateInSampleSize(bounds.outWidth, bounds.outHeight, TARGET_ARTWORK_PX)
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        return BitmapFactory.decodeFile(path, opts)
    }

    private fun downloadSampledBitmap(rawUrl: String): Bitmap? {
        val conn = (URL(rawUrl).openConnection() as? HttpURLConnection) ?: return null
        return try {
            conn.connectTimeout = 5000
            conn.readTimeout = 8000
            conn.instanceFollowRedirects = true
            conn.connect()
            if (conn.responseCode !in 200..299) return null
            val bytes = conn.inputStream.use { it.readBytes() }
            if (bytes.isEmpty()) return null

            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null

            val opts = BitmapFactory.Options().apply {
                inSampleSize = calculateInSampleSize(bounds.outWidth, bounds.outHeight, TARGET_ARTWORK_PX)
                inPreferredConfig = Bitmap.Config.ARGB_8888
            }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, opts)
        } finally {
            conn.disconnect()
        }
    }

    private fun calculateInSampleSize(width: Int, height: Int, target: Int): Int {
        var inSampleSize = 1
        val minSide = min(width, height)
        while ((minSide / inSampleSize) >= target * 2) {
            inSampleSize *= 2
        }
        return inSampleSize.coerceAtLeast(1)
    }

    private fun centerCropSquare(source: Bitmap, targetSize: Int): Bitmap {
        val size = min(source.width, source.height)
        val x = ((source.width - size) / 2).coerceAtLeast(0)
        val y = ((source.height - size) / 2).coerceAtLeast(0)
        val square = if (source.width == size && source.height == size) {
            source
        } else {
            Bitmap.createBitmap(source, x, y, size, size)
        }
        if (square.width == targetSize && square.height == targetSize) {
            return square
        }
        val scaled = Bitmap.createScaledBitmap(square, targetSize, targetSize, true)
        if (square !== source && scaled !== square) {
            square.recycle()
        }
        return scaled
    }

    private fun writeJpegCache(cacheFile: File, bitmap: Bitmap): String? {
        return try {
            cacheFile.parentFile?.mkdirs()
            FileOutputStream(cacheFile).use { out ->
                bitmap.compress(Bitmap.CompressFormat.JPEG, 88, out)
                out.flush()
            }
            cacheFile.absolutePath
        } catch (_: Exception) {
            null
        }
    }
}
