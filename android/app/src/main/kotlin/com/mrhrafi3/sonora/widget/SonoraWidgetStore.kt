package com.mrhrafi3.sonora.widget

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Shader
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
    val dominantColor: Int,
    val positionMs: Long,
    val durationMs: Long,
    val lyricPrev: String,
    val lyricCurrent: String,
    val lyricNext: String,
)

object SonoraWidgetStore {
    private const val PREFS_NAME = "sonora_home_widget_prefs"
    private const val KEY_TITLE = "title"
    private const val KEY_ARTIST = "artist"
    private const val KEY_IS_PLAYING = "is_playing"
    private const val KEY_HAS_TRACK = "has_track"
    private const val KEY_ARTWORK_KEY = "artwork_key"
    private const val KEY_ARTWORK_CACHE_PATH = "artwork_cache_path"
    private const val KEY_DOMINANT_COLOR = "dominant_color"
    private const val KEY_POSITION_MS = "position_ms"
    private const val KEY_DURATION_MS = "duration_ms"
    private const val KEY_LYRIC_PREV = "lyric_prev"
    private const val KEY_LYRIC_CURRENT = "lyric_current"
    private const val KEY_LYRIC_NEXT = "lyric_next"

    private const val DEFAULT_ACCENT_COLOR = 0xFF3E2A33.toInt()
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
            dominantColor = prefs.getInt(KEY_DOMINANT_COLOR, DEFAULT_ACCENT_COLOR),
            positionMs = prefs.getLong(KEY_POSITION_MS, 0L),
            durationMs = prefs.getLong(KEY_DURATION_MS, 0L),
            lyricPrev = prefs.getString(KEY_LYRIC_PREV, "") ?: "",
            lyricCurrent = prefs.getString(KEY_LYRIC_CURRENT, "") ?: "",
            lyricNext = prefs.getString(KEY_LYRIC_NEXT, "") ?: "",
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
        positionMs: Long,
        durationMs: Long,
        lyricPrev: String,
        lyricCurrent: String,
        lyricNext: String,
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
        val artDir = File(appContext.cacheDir, "widget_art")
        val cacheFile = File(artDir, "current_art.jpg")
        val squareBgFile = File(artDir, "bg_square_glass.png")
        val lyricsWideBgFile = File(artDir, "bg_lyrics_wide_glass.png")
        val cacheValid = artworkKey.isNotEmpty() &&
            artworkKey == previousKey &&
            previousCachePath == cacheFile.absolutePath &&
            cacheFile.exists() &&
            cacheFile.length() > 0L &&
            squareBgFile.exists() &&
            lyricsWideBgFile.exists()

        val editor = prefs.edit()
            .putString(KEY_TITLE, title.ifBlank { "SONORA" })
            .putString(KEY_ARTIST, artist.ifBlank { "SONORA" })
            .putBoolean(KEY_IS_PLAYING, isPlaying)
            .putBoolean(KEY_HAS_TRACK, hasTrack)
            .putLong(KEY_POSITION_MS, positionMs.coerceAtLeast(0L))
            .putLong(KEY_DURATION_MS, durationMs.coerceAtLeast(0L))
            .putString(KEY_LYRIC_PREV, lyricPrev)
            .putString(KEY_LYRIC_CURRENT, lyricCurrent)
            .putString(KEY_LYRIC_NEXT, lyricNext)

        if (artworkKey.isEmpty()) {
            editor.putString(KEY_ARTWORK_KEY, "")
            editor.putString(KEY_ARTWORK_CACHE_PATH, "")
            editor.putInt(KEY_DOMINANT_COLOR, DEFAULT_ACCENT_COLOR)
            editor.apply()
            if (cacheFile.exists()) cacheFile.delete()
            if (squareBgFile.exists()) squareBgFile.delete()
            if (lyricsWideBgFile.exists()) lyricsWideBgFile.delete()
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
                val dominant = extractDominantColor(cropped)
                val savedPath = writeJpegCache(cacheFile, cropped)
                val squareGlass = createSquareArtworkGlassBitmap(cropped, dominant)
                writePngCache(squareBgFile, squareGlass)
                squareGlass.recycle()
                val wideFadeGlass = createWideFadeArtworkGlassBitmap(cropped, dominant)
                writePngCache(lyricsWideBgFile, wideFadeGlass)
                wideFadeGlass.recycle()
                cropped.recycle()

                if (savedPath != null && latestArtworkKey == artworkKey) {
                    prefs.edit()
                        .putString(KEY_ARTWORK_KEY, artworkKey)
                        .putString(KEY_ARTWORK_CACHE_PATH, savedPath)
                        .putInt(KEY_DOMINANT_COLOR, dominant)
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

    fun loadCachedSquareGlassBitmap(context: Context): Bitmap? {
        val file = File(File(context.cacheDir, "widget_art"), "bg_square_glass.png")
        if (!file.exists() || file.length() == 0L) return null
        return try {
            BitmapFactory.decodeFile(file.absolutePath)
        } catch (_: Exception) {
            null
        }
    }

    fun loadCachedLyricsWideGlassBitmap(context: Context): Bitmap? {
        val file = File(File(context.cacheDir, "widget_art"), "bg_lyrics_wide_glass.png")
        if (!file.exists() || file.length() == 0L) return null
        return try {
            BitmapFactory.decodeFile(file.absolutePath)
        } catch (_: Exception) {
            null
        }
    }

    /**
     * Full-bleed rounded album artwork with a subtle dark Liquid Glass veil,
     * specular highlight, and gentle glass rim for the 2×2 Live Lyrics widget.
     */
    fun createSquareArtworkGlassBitmap(artwork: Bitmap?, accentColor: Int): Bitmap {
        val size = 320
        val radius = 44f
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val rect = RectF(0f, 0f, size.toFloat(), size.toFloat())

        if (artwork != null) {
            val layerCount = canvas.saveLayer(rect, null)
            val maskPaint = Paint(Paint.ANTI_ALIAS_FLAG)
            canvas.drawRoundRect(rect, radius, radius, maskPaint)
            val artPaint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG).apply {
                xfermode = PorterDuffXfermode(PorterDuff.Mode.SRC_IN)
            }
            canvas.drawBitmap(artwork, null, rect, artPaint)
            canvas.restoreToCount(layerCount)
        }

        val r = Color.red(accentColor)
        val g = Color.green(accentColor)
        val b = Color.blue(accentColor)
        val topTint = Color.argb(if (artwork != null) 118 else 188, (r * 0.65f).toInt(), (g * 0.65f).toInt(), (b * 0.65f).toInt())
        val midTint = Color.argb(if (artwork != null) 142 else 174, (r * 0.35f + 8).toInt(), (g * 0.35f + 8).toInt(), (b * 0.35f + 12).toInt())
        val bottomDark = Color.argb(if (artwork != null) 196 else 204, 10, 11, 16)

        val veilPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = LinearGradient(
                0f,
                0f,
                0f,
                size.toFloat(),
                intArrayOf(topTint, midTint, bottomDark),
                floatArrayOf(0f, 0.52f, 1f),
                Shader.TileMode.CLAMP,
            )
        }
        canvas.drawRoundRect(rect, radius, radius, veilPaint)

        val glossPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = LinearGradient(
                0f,
                0f,
                0f,
                size * 0.45f,
                intArrayOf(0x30FFFFFF, 0x08FFFFFF, 0x00FFFFFF),
                floatArrayOf(0f, 0.45f, 1f),
                Shader.TileMode.CLAMP,
            )
        }
        canvas.drawRoundRect(rect, radius, radius, glossPaint)

        val rimPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 1.6f
            color = 0x33FFFFFF
        }
        canvas.drawRoundRect(RectF(1f, 1f, size - 1f, size - 1f), radius, radius, rimPaint)
        return bitmap
    }

    /**
     * Horizontal artwork-fade + borderless translucent Liquid Glass card for the
     * 4×2 Glass Lyrics Bar widget: artwork is visible on the left and fades smoothly
     * toward transparency on the right to blend with the launcher wallpaper.
     */
    fun createWideFadeArtworkGlassBitmap(artwork: Bitmap?, accentColor: Int): Bitmap {
        val width = 640
        val height = 240
        val radius = 42f
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val fullRect = RectF(0f, 0f, width.toFloat(), height.toFloat())

        // Clip entire composition cleanly to rounded outer corners with zero outer stroke.
        val outerLayer = canvas.saveLayer(fullRect, null)
        canvas.drawRoundRect(fullRect, radius, radius, Paint(Paint.ANTI_ALIAS_FLAG))

        val r = Color.red(accentColor)
        val g = Color.green(accentColor)
        val b = Color.blue(accentColor)

        val baseLeft = Color.argb(176, (r * 0.55f + 10).toInt(), (g * 0.55f + 10).toInt(), (b * 0.55f + 14).toInt())
        val baseMid = Color.argb(130, (r * 0.35f + 14).toInt(), (g * 0.35f + 14).toInt(), (b * 0.35f + 20).toInt())
        val baseRight = Color.argb(82, 18, 20, 26)
        val basePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            xfermode = PorterDuffXfermode(PorterDuff.Mode.SRC_IN)
            shader = LinearGradient(
                0f,
                0f,
                width.toFloat(),
                0f,
                intArrayOf(baseLeft, baseMid, baseRight),
                floatArrayOf(0f, 0.52f, 1f),
                Shader.TileMode.CLAMP,
            )
        }
        canvas.drawRect(fullRect, basePaint)

        if (artwork != null) {
            val artLayer = canvas.saveLayer(fullRect, null)
            val artWidth = 420f
            val artDst = RectF(0f, -90f, artWidth, height + 90f)
            canvas.drawBitmap(artwork, null, artDst, Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG))

            // Smooth horizontal fade from left artwork into translucent right glass.
            val fadePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                xfermode = PorterDuffXfermode(PorterDuff.Mode.DST_IN)
                shader = LinearGradient(
                    0f,
                    0f,
                    artWidth,
                    0f,
                    intArrayOf(0xE8000000.toInt(), 0xC4000000.toInt(), 0x45000000, 0x00000000),
                    floatArrayOf(0f, 0.38f, 0.72f, 1f),
                    Shader.TileMode.CLAMP,
                )
            }
            canvas.drawRect(fullRect, fadePaint)
            canvas.restoreToCount(artLayer)

            // Subtle dark readability gradient over left artwork + soft glass unify.
            val readVeil = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                shader = LinearGradient(
                    0f,
                    0f,
                    width.toFloat(),
                    0f,
                    intArrayOf(0x6E0A0B10, 0x520C0E14, 0x24101218),
                    floatArrayOf(0f, 0.5f, 1f),
                    Shader.TileMode.CLAMP,
                )
            }
            canvas.drawRect(fullRect, readVeil)
        }

        // Top-down Liquid Glass specular reflection across the card.
        val glossPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = LinearGradient(
                0f,
                0f,
                0f,
                height * 0.55f,
                intArrayOf(0x28FFFFFF, 0x08FFFFFF, 0x00FFFFFF),
                floatArrayOf(0f, 0.45f, 1f),
                Shader.TileMode.CLAMP,
            )
        }
        canvas.drawRect(fullRect, glossPaint)
        canvas.restoreToCount(outerLayer)

        return bitmap
    }

    fun createRoundedBitmap(source: Bitmap, cornerRadiusPx: Float = 14f): Bitmap {
        val output = Bitmap.createBitmap(source.width, source.height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(output)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        val rect = Rect(0, 0, source.width, source.height)
        val rectF = RectF(rect)
        canvas.drawRoundRect(rectF, cornerRadiusPx, cornerRadiusPx, paint)
        paint.xfermode = PorterDuffXfermode(PorterDuff.Mode.SRC_IN)
        canvas.drawBitmap(source, rect, rect, paint)
        return output
    }

    fun createCircularBitmap(source: Bitmap): Bitmap {
        val size = min(source.width, source.height)
        val output = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(output)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        val radius = size / 2f
        canvas.drawCircle(radius, radius, radius, paint)
        paint.xfermode = PorterDuffXfermode(PorterDuff.Mode.SRC_IN)
        val srcRect = Rect(0, 0, source.width, source.height)
        val dstRect = Rect(0, 0, size, size)
        canvas.drawBitmap(source, srcRect, dstRect, paint)
        return output
    }

    /**
     * Renders a semi-transparent glossy Liquid Glass rounded card tinted by [accentColor]
     * so launcher wallpapers subtly show through and the palette adapts per song.
     */
    fun createGlassBackgroundBitmap(
        widthPx: Int,
        heightPx: Int,
        cornerRadiusPx: Float,
        accentColor: Int,
    ): Bitmap {
        val bitmap = Bitmap.createBitmap(widthPx, heightPx, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val rect = RectF(1f, 1f, widthPx - 1f, heightPx - 1f)

        val r = Color.red(accentColor)
        val g = Color.green(accentColor)
        val b = Color.blue(accentColor)

        val topLeft = Color.argb(182, (r * 0.78f).toInt(), (g * 0.78f).toInt(), (b * 0.78f).toInt())
        val mid = Color.argb(164, (r * 0.45f).toInt(), (g * 0.45f).toInt(), (b * 0.45f).toInt())
        val bottomRight = Color.argb(190, (r * 0.25f + 12).toInt(), (g * 0.25f + 12).toInt(), (b * 0.25f + 16).toInt())

        val basePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = LinearGradient(
                0f,
                0f,
                widthPx.toFloat(),
                heightPx.toFloat(),
                intArrayOf(topLeft, mid, bottomRight),
                floatArrayOf(0f, 0.55f, 1f),
                Shader.TileMode.CLAMP,
            )
        }
        canvas.drawRoundRect(rect, cornerRadiusPx, cornerRadiusPx, basePaint)

        // Subtle top-down Liquid Glass specular gloss sheen.
        val glossPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = LinearGradient(
                0f,
                0f,
                0f,
                heightPx * 0.58f,
                intArrayOf(0x36FFFFFF, 0x0DFFFFFF, 0x00FFFFFF),
                floatArrayOf(0f, 0.45f, 1f),
                Shader.TileMode.CLAMP,
            )
        }
        canvas.drawRoundRect(rect, cornerRadiusPx, cornerRadiusPx, glossPaint)

        // Crisp frosted edge highlight.
        val borderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 2f
            color = 0x45FFFFFF
        }
        canvas.drawRoundRect(rect, cornerRadiusPx, cornerRadiusPx, borderPaint)

        return bitmap
    }

    private fun extractDominantColor(bitmap: Bitmap): Int {
        val sample = Bitmap.createScaledBitmap(bitmap, 16, 16, true)
        var rSum = 0f
        var gSum = 0f
        var bSum = 0f
        var weightSum = 0f
        val hsv = FloatArray(3)

        for (y in 0 until 16) {
            for (x in 0 until 16) {
                val pixel = sample.getPixel(x, y)
                Color.colorToHSV(pixel, hsv)
                val sat = hsv[1]
                val valLum = hsv[2]
                // Prefer rich mid-tone colors over pure black/white backgrounds.
                val weight = 0.25f + sat * 1.5f + (1f - kotlin.math.abs(valLum - 0.55f))
                rSum += Color.red(pixel) * weight
                gSum += Color.green(pixel) * weight
                bSum += Color.blue(pixel) * weight
                weightSum += weight
            }
        }
        if (sample !== bitmap) {
            sample.recycle()
        }
        if (weightSum <= 0f) return DEFAULT_ACCENT_COLOR

        val avgColor = Color.rgb(
            (rSum / weightSum).toInt().coerceIn(0, 255),
            (gSum / weightSum).toInt().coerceIn(0, 255),
            (bSum / weightSum).toInt().coerceIn(0, 255),
        )
        Color.colorToHSV(avgColor, hsv)
        hsv[1] = hsv[1].coerceIn(0.28f, 0.85f)
        hsv[2] = hsv[2].coerceIn(0.32f, 0.72f)
        return Color.HSVToColor(hsv)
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

    private fun writePngCache(cacheFile: File, bitmap: Bitmap): String? {
        return try {
            cacheFile.parentFile?.mkdirs()
            FileOutputStream(cacheFile).use { out ->
                bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
                out.flush()
            }
            cacheFile.absolutePath
        } catch (_: Exception) {
            null
        }
    }
}
