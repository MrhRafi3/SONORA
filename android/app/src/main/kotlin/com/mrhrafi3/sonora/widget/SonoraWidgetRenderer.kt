package com.mrhrafi3.sonora.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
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
    }

    fun updateSquareWidgets(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        val snapshot = SonoraWidgetStore.read(context)
        val artwork = SonoraWidgetStore.loadCachedBitmap(snapshot)

        for (widgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_sonora_square)
            views.setTextViewText(R.id.widget_square_title, snapshot.title)
            views.setTextViewText(R.id.widget_square_artist, snapshot.artist)
            views.setImageViewResource(
                R.id.widget_square_play_pause,
                if (snapshot.isPlaying) R.drawable.ic_widget_pause else R.drawable.ic_widget_play,
            )

            if (artwork != null) {
                views.setImageViewBitmap(R.id.widget_square_artwork, artwork)
            } else {
                views.setImageViewResource(R.id.widget_square_artwork, R.drawable.widget_square_bg)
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

        for (widgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_sonora_wide)
            views.setTextViewText(
                R.id.widget_wide_badge,
                if (snapshot.isPlaying) "NOW PLAYING" else "SONORA",
            )
            views.setTextViewText(R.id.widget_wide_title, snapshot.title)
            views.setTextViewText(R.id.widget_wide_artist, snapshot.artist)
            views.setImageViewResource(
                R.id.widget_wide_play_pause,
                if (snapshot.isPlaying) R.drawable.ic_widget_pause else R.drawable.ic_widget_play,
            )

            if (artwork != null) {
                views.setImageViewBitmap(R.id.widget_wide_artwork, artwork)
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
