package com.mrhrafi3.sonora.widget

import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.KeyEvent
import com.mrhrafi3.sonora.MainActivity

class SonoraWidgetActionReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION_PREV = "com.mrhrafi3.sonora.widget.ACTION_PREV"
        const val ACTION_PLAY_PAUSE = "com.mrhrafi3.sonora.widget.ACTION_PLAY_PAUSE"
        const val ACTION_NEXT = "com.mrhrafi3.sonora.widget.ACTION_NEXT"
        private const val MEDIA_BUTTON_RECEIVER = "com.ryanheise.audioservice.MediaButtonReceiver"
    }

    override fun onReceive(context: Context, intent: Intent) {
        val keyCode = when (intent.action) {
            ACTION_PREV -> KeyEvent.KEYCODE_MEDIA_PREVIOUS
            ACTION_PLAY_PAUSE -> KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE
            ACTION_NEXT -> KeyEvent.KEYCODE_MEDIA_NEXT
            else -> return
        }

        if (!SonoraWidgetStore.hasTrack(context)) {
            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            }
            context.startActivity(launchIntent)
            return
        }

        val mediaButtonComponent = ComponentName(context.packageName, MEDIA_BUTTON_RECEIVER)
        val downIntent = Intent(Intent.ACTION_MEDIA_BUTTON).apply {
            component = mediaButtonComponent
            putExtra(Intent.EXTRA_KEY_EVENT, KeyEvent(KeyEvent.ACTION_DOWN, keyCode))
        }
        val upIntent = Intent(Intent.ACTION_MEDIA_BUTTON).apply {
            component = mediaButtonComponent
            putExtra(Intent.EXTRA_KEY_EVENT, KeyEvent(KeyEvent.ACTION_UP, keyCode))
        }
        context.sendBroadcast(downIntent)
        context.sendBroadcast(upIntent)
    }
}
