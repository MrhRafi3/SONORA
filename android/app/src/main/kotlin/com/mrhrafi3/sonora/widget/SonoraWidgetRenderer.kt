package com.mrhrafi3.sonora.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews
import com.mrhrafi3.sonora.MainActivity
import com.mrhrafi3.sonora.R

object SonoraWidgetRenderer {
    fun syncFromFlutter(
        context: Context,
        title: String,
        artist: String,
        isPlaying: Boolean,
        hasTrack: Boolean,
        artworkPath: String?,
        artworkUrl: String?,
        positionMs: Long = 0L,
        durationMs: Long = 0L,
        lyricPrev: String = "",
        lyricCurrent: String = "",
        lyricNext: String = "",
    ) {
        val appContext = context.applicationContext
        SonoraWidgetStore.saveAndPrepareArtwork(
            context = appContext,
            title = title,
            artist = artist,
            isPlaying = isPlaying,
            hasTrack = hasTrack,
            artworkPath = artworkPath,
            artworkUrl = artworkUrl,
            positionMs = positionMs,
            durationMs = durationMs,
            lyricPrev = lyricPrev,
            lyricCurrent = lyricCurrent,
            lyricNext = lyricNext,
            onArtworkUpdated = { updateAllWidgets(appContext) },
        )
        updateAllWidgets(appContext)
    }

    fun updateAllWidgets(context: Context) {
        val appContext = context.applicationContext
        val manager = AppWidgetManager.getInstance(appContext)

        val squareIds = manager.getAppWidgetIds(
            ComponentName(appContext, SonoraSquareWidgetProvider::class.java),
        )
        if (squareIds.isNotEmpty()) {
            updateSquareWidgets(appContext, manager, squareIds)
        }

        val wideIds = manager.getAppWidgetIds(
            ComponentName(appContext, SonoraWideWidgetProvider::class.java),
        )
        if (wideIds.isNotEmpty()) {
            updateWideWidgets(appContext, manager, wideIds)
        }

        val lyricsWideIds = manager.getAppWidgetIds(
            ComponentName(appContext, SonoraLyricsWideWidgetProvider::class.java),
        )
        if (lyricsWideIds.isNotEmpty()) {
            updateLyricsWideWidgets(appContext, manager, lyricsWideIds)
        }
    }

    fun updateSquareWidgets(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        val snapshot = SonoraWidgetStore.read(context)
        val artwork = SonoraWidgetStore.loadCachedBitmap(snapshot)
        val circularArtwork = artwork?.let { SonoraWidgetStore.createCircularBitmap(it) }
        val glassBg = SonoraWidgetStore.loadCachedSquareGlassBitmap(context)
            ?: SonoraWidgetStore.createSquareArtworkGlassBitmap(artwork, snapshot.dominantColor)

        val currentLyric = resolveCurrentLyric(snapshot)

        for (widgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_sonora_square)
            views.setImageViewBitmap(R.id.widget_square_glass_bg, glassBg)

            views.setTextViewText(R.id.widget_lyrics_prev, snapshot.lyricPrev)
            views.setViewVisibility(
                R.id.widget_lyrics_prev,
                if (snapshot.lyricPrev.isNotBlank()) View.VISIBLE else View.GONE,
            )
            views.setTextViewText(R.id.widget_lyrics_current, currentLyric)
            views.setTextViewText(R.id.widget_lyrics_next, snapshot.lyricNext)
            views.setViewVisibility(
                R.id.widget_lyrics_next,
                if (snapshot.lyricNext.isNotBlank()) View.VISIBLE else View.GONE,
            )

            views.setTextViewText(R.id.widget_square_title, snapshot.title)
            views.setTextViewText(R.id.widget_square_artist, snapshot.artist)
            views.setImageViewResource(
                R.id.widget_square_play_pause,
                if (snapshot.isPlaying) R.drawable.ic_widget_pause else R.drawable.ic_widget_play,
            )

            if (circularArtwork != null) {
                views.setImageViewBitmap(R.id.widget_square_artwork, circularArtwork)
            } else {
                views.setImageViewResource(R.id.widget_square_artwork, R.drawable.widget_art_placeholder)
            }

            views.setOnClickPendingIntent(R.id.widget_square_root, launchAppIntent(context, 100))
            views.setOnClickPendingIntent(
                R.id.widget_square_prev,
                actionIntent(context, SonoraWidgetActionReceiver.ACTION_PREV, 101),
            )
            views.setOnClickPendingIntent(
                R.id.widget_square_play_pause,
                actionIntent(context, SonoraWidgetActionReceiver.ACTION_PLAY_PAUSE, 102),
            )
            views.setOnClickPendingIntent(
                R.id.widget_square_next,
                actionIntent(context, SonoraWidgetActionReceiver.ACTION_NEXT, 103),
            )

            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }

    fun updateWideWidgets(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        val snapshot = SonoraWidgetStore.read(context)
        val artwork = SonoraWidgetStore.loadCachedBitmap(snapshot)
        val sleeveArtwork = artwork?.let { SonoraWidgetStore.createRoundedBitmap(it, 12f) }
        val glassBg = SonoraWidgetStore.createGlassBackgroundBitmap(
            widthPx = 560,
            heightPx = 220,
            cornerRadiusPx = 38f,
            accentColor = snapshot.dominantColor,
        )

        val (positionMs, durationMs, progress) = computeProgress(snapshot)
        val currentLyric = resolveCurrentLyric(snapshot)

        for (widgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_sonora_wide)
            views.setImageViewBitmap(R.id.widget_wide_glass_bg, glassBg)
            views.setTextViewText(R.id.widget_wide_title, snapshot.title)
            views.setTextViewText(R.id.widget_wide_artist, snapshot.artist)
            views.setTextViewText(R.id.widget_wide_lyric, currentLyric)
            views.setProgressBar(R.id.widget_wide_progress, 1000, progress, false)
            views.setTextViewText(R.id.widget_wide_elapsed, formatDuration(positionMs))
            views.setTextViewText(R.id.widget_wide_duration, formatDuration(durationMs))
            views.setTextViewText(
                R.id.widget_wide_badge,
                if (snapshot.isPlaying) "PLAYING" else "SONORA",
            )
            views.setImageViewResource(
                R.id.widget_wide_play_pause,
                if (snapshot.isPlaying) R.drawable.ic_widget_pause else R.drawable.ic_widget_play,
            )

            if (sleeveArtwork != null) {
                views.setImageViewBitmap(R.id.widget_wide_artwork, sleeveArtwork)
            } else {
                views.setImageViewResource(R.id.widget_wide_artwork, R.drawable.widget_art_placeholder)
            }

            views.setOnClickPendingIntent(R.id.widget_wide_root, launchAppIntent(context, 200))
            views.setOnClickPendingIntent(
                R.id.widget_wide_prev,
                actionIntent(context, SonoraWidgetActionReceiver.ACTION_PREV, 201),
            )
            views.setOnClickPendingIntent(
                R.id.widget_wide_play_pause,
                actionIntent(context, SonoraWidgetActionReceiver.ACTION_PLAY_PAUSE, 202),
            )
            views.setOnClickPendingIntent(
                R.id.widget_wide_next,
                actionIntent(context, SonoraWidgetActionReceiver.ACTION_NEXT, 203),
            )

            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }

    fun updateLyricsWideWidgets(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        val snapshot = SonoraWidgetStore.read(context)
        val artwork = SonoraWidgetStore.loadCachedBitmap(snapshot)
        val roundedArtwork = artwork?.let { SonoraWidgetStore.createRoundedBitmap(it, 22f) }
        val glassBg = SonoraWidgetStore.loadCachedLyricsWideGlassBitmap(context)
            ?: SonoraWidgetStore.createWideFadeArtworkGlassBitmap(artwork, snapshot.dominantColor)

        val (positionMs, durationMs, progress) = computeProgress(snapshot)
        val currentLyric = resolveCurrentLyric(snapshot)

        for (widgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_sonora_lyrics_wide)
            views.setImageViewBitmap(R.id.widget_lw_glass_bg, glassBg)

            views.setTextViewText(
                R.id.widget_lw_status,
                if (snapshot.isPlaying) "NOW PLAYING" else "SONORA",
            )
            views.setTextViewText(R.id.widget_lw_title, snapshot.title)
            views.setTextViewText(R.id.widget_lw_artist, snapshot.artist)
            views.setProgressBar(R.id.widget_lw_progress, 1000, progress, false)
            views.setTextViewText(R.id.widget_lw_elapsed, formatDuration(positionMs))
            views.setTextViewText(R.id.widget_lw_duration, formatDuration(durationMs))
            views.setImageViewResource(
                R.id.widget_lw_play_pause,
                if (snapshot.isPlaying) R.drawable.ic_widget_pause else R.drawable.ic_widget_play,
            )

            views.setTextViewText(R.id.widget_lw_lyric_prev, snapshot.lyricPrev)
            views.setViewVisibility(
                R.id.widget_lw_lyric_prev,
                if (snapshot.lyricPrev.isNotBlank()) View.VISIBLE else View.GONE,
            )
            views.setTextViewText(R.id.widget_lw_lyric_current, currentLyric)
            views.setTextViewText(R.id.widget_lw_lyric_next, snapshot.lyricNext)
            views.setViewVisibility(
                R.id.widget_lw_lyric_next,
                if (snapshot.lyricNext.isNotBlank()) View.VISIBLE else View.GONE,
            )

            if (roundedArtwork != null) {
                views.setImageViewBitmap(R.id.widget_lw_artwork, roundedArtwork)
            } else {
                views.setImageViewResource(R.id.widget_lw_artwork, R.drawable.widget_art_placeholder)
            }

            views.setOnClickPendingIntent(R.id.widget_lw_root, launchAppIntent(context, 300))
            views.setOnClickPendingIntent(
                R.id.widget_lw_prev,
                actionIntent(context, SonoraWidgetActionReceiver.ACTION_PREV, 301),
            )
            views.setOnClickPendingIntent(
                R.id.widget_lw_play_pause,
                actionIntent(context, SonoraWidgetActionReceiver.ACTION_PLAY_PAUSE, 302),
            )
            views.setOnClickPendingIntent(
                R.id.widget_lw_next,
                actionIntent(context, SonoraWidgetActionReceiver.ACTION_NEXT, 303),
            )

            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }

    private fun resolveCurrentLyric(snapshot: WidgetPlaybackSnapshot): String {
        return when {
            snapshot.lyricCurrent.isNotBlank() -> snapshot.lyricCurrent
            snapshot.hasTrack -> snapshot.title
            else -> "Tap to play music"
        }
    }

    private fun computeProgress(snapshot: WidgetPlaybackSnapshot): Triple<Long, Long, Int> {
        val durationMs = snapshot.durationMs.coerceAtLeast(0L)
        val positionMs = snapshot.positionMs.coerceIn(0L, durationMs.coerceAtLeast(snapshot.positionMs))
        val progress = if (durationMs > 0L) {
            ((positionMs * 1000L) / durationMs).toInt().coerceIn(0, 1000)
        } else {
            0
        }
        return Triple(positionMs, durationMs, progress)
    }

    private fun formatDuration(ms: Long): String {
        val totalSeconds = (ms / 1000L).coerceAtLeast(0L)
        val minutes = totalSeconds / 60L
        val seconds = totalSeconds % 60L
        return "$minutes:${seconds.toString().padStart(2, '0')}"
    }

    private fun launchAppIntent(context: Context, requestCode: Int): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        return PendingIntent.getActivity(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun actionIntent(context: Context, action: String, requestCode: Int): PendingIntent {
        val intent = Intent(context, SonoraWidgetActionReceiver::class.java).apply {
            this.action = action
        }
        return PendingIntent.getBroadcast(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
