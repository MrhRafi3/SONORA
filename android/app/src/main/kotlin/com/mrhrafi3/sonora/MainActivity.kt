package com.mrhrafi3.sonora

import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import android.provider.MediaStore
import android.provider.Settings
import androidx.core.content.FileProvider
import androidx.core.content.pm.PackageInfoCompat
import com.mrhrafi3.sonora.widget.SonoraWidgetRenderer
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

class MainActivity : AudioServiceActivity() {
    private val channelName = "com.mrhrafi3.sonora/mediastore"
    private val updateChannelName = "com.mrhrafi3.sonora/app_update"
    private val systemChannelName = "com.mrhrafi3.sonora/system"
    private val homeWidgetChannelName = "com.mrhrafi3.sonora/home_widget"
    private val networkEventsChannelName = "com.mrhrafi3.sonora/network_events"
    private val executor: ExecutorService = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var networkCallback: ConnectivityManager.NetworkCallback? = null
    private var networkEventSink: EventChannel.EventSink? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "getSdkInt" -> result.success(Build.VERSION.SDK_INT)
                "queryAudioTracks" -> {
                    executor.execute {
                        try {
                            val tracks = queryAudioTracks()
                            mainHandler.post { result.success(tracks) }
                        } catch (e: Exception) {
                            mainHandler.post {
                                result.error("MEDIASTORE_ERROR", e.localizedMessage, null)
                            }
                        }
                    }
                }
                "openExternalUrl" -> {
                    val rawUrl = call.argument<String>("url")
                    val uri = rawUrl?.let { parseHttpsUri(it) }
                    if (uri != null) {
                        try {
                            val intent = Intent(Intent.ACTION_VIEW, uri).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            applicationContext.startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("OPEN_URL_ERROR", e.localizedMessage, null)
                        }
                    } else {
                        result.error("INVALID_URL", "Only valid https:// URLs are supported.", null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, updateChannelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "getSupportedAbis" -> result.success(Build.SUPPORTED_ABIS.toList())
                "getInstalledVersion" -> {
                    try {
                        val pkgInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            packageManager.getPackageInfo(
                                packageName,
                                PackageManager.PackageInfoFlags.of(0)
                            )
                        } else {
                            @Suppress("DEPRECATION")
                            packageManager.getPackageInfo(packageName, 0)
                        }
                        result.success(
                            mapOf(
                                "versionName" to (pkgInfo.versionName ?: "1.0.3"),
                                "versionCode" to PackageInfoCompat.getLongVersionCode(pkgInfo)
                            )
                        )
                    } catch (e: Exception) {
                        result.error("VERSION_ERROR", e.localizedMessage, null)
                    }
                }
                "canRequestPackageInstalls" -> {
                    val allowed = Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
                        packageManager.canRequestPackageInstalls()
                    result.success(allowed)
                }
                "openUnknownAppSourcesSettings" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        try {
                            val intent = Intent(
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:$packageName")
                            ).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("SETTINGS_ERROR", e.localizedMessage, null)
                        }
                    } else {
                        result.success(true)
                    }
                }
                "installApk" -> {
                    val filePath = call.argument<String>("filePath")
                    if (filePath.isNullOrBlank()) {
                        result.error("INVALID_ARGUMENT", "Missing APK filePath.", null)
                        return@setMethodCallHandler
                    }
                    try {
                        val updatesDir = File(cacheDir, "sonora_updates").canonicalFile
                        val apkFile = File(filePath).canonicalFile
                        val updatesPrefix = updatesDir.path + File.separator
                        if (!apkFile.path.startsWith(updatesPrefix)) {
                            result.error(
                                "INVALID_PATH",
                                "APK must reside inside the sonora_updates cache directory.",
                                null
                            )
                            return@setMethodCallHandler
                        }
                        if (!apkFile.exists() || !apkFile.isFile) {
                            result.error("MISSING_APK", "Downloaded APK file not found.", null)
                            return@setMethodCallHandler
                        }
                        val contentUri = FileProvider.getUriForFile(
                            this,
                            "$packageName.fileprovider",
                            apkFile
                        )
                        val intent = Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(contentUri, "application/vnd.android.package-archive")
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("INSTALL_ERROR", e.localizedMessage, null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, systemChannelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "getNetworkStatus" -> {
                    try {
                        result.success(readNetworkSnapshot())
                    } catch (e: Exception) {
                        result.error("NETWORK_ERROR", e.localizedMessage, null)
                    }
                }
                "getAvailableStorageBytes" -> {
                    try {
                        val stat = StatFs(filesDir.absolutePath)
                        result.success(stat.availableBytes)
                    } catch (e: Exception) {
                        result.error("STORAGE_ERROR", e.localizedMessage, null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, homeWidgetChannelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "updateWidget" -> {
                    val title = call.argument<String>("title") ?: "SONORA"
                    val artist = call.argument<String>("artist") ?: "Tap to play music"
                    val isPlaying = call.argument<Boolean>("isPlaying") ?: false
                    val hasTrack = call.argument<Boolean>("hasTrack") ?: false
                    val artworkPath = call.argument<String>("artworkPath")
                    val artworkUrl = call.argument<String>("artworkUrl")
                    val positionMs = call.argument<Number>("positionMs")?.toLong() ?: 0L
                    val durationMs = call.argument<Number>("durationMs")?.toLong() ?: 0L
                    val lyricPrev = call.argument<String>("lyricPrev") ?: ""
                    val lyricCurrent = call.argument<String>("lyricCurrent") ?: ""
                    val lyricNext = call.argument<String>("lyricNext") ?: ""
                    SonoraWidgetRenderer.syncFromFlutter(
                        context = applicationContext,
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
                    )
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, networkEventsChannelName).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    networkEventSink = events
                    registerNetworkCallback()
                }

                override fun onCancel(arguments: Any?) {
                    unregisterNetworkCallback()
                    networkEventSink = null
                }
            }
        )
    }

    override fun onDestroy() {
        unregisterNetworkCallback()
        networkEventSink = null
        executor.shutdown()
        super.onDestroy()
    }

    private fun readNetworkSnapshot(): Map<String, Boolean> {
        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            ?: return mapOf(
                "hasNetwork" to false,
                "hasInternet" to false,
                "isValidated" to false,
                "isCaptivePortal" to false,
                "isWifi" to false,
            )

        val network = cm.activeNetwork
        val caps = network?.let { cm.getNetworkCapabilities(it) }
        if (network == null || caps == null) {
            return mapOf(
                "hasNetwork" to false,
                "hasInternet" to false,
                "isValidated" to false,
                "isCaptivePortal" to false,
                "isWifi" to false,
            )
        }

        val hasInternet = caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
        val isValidated = caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
        val isCaptivePortal = caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_CAPTIVE_PORTAL)
        val isWifi = caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ||
            caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET)

        return mapOf(
            "hasNetwork" to true,
            "hasInternet" to hasInternet,
            "isValidated" to isValidated,
            "isCaptivePortal" to isCaptivePortal,
            "isWifi" to isWifi,
        )
    }

    private fun registerNetworkCallback() {
        unregisterNetworkCallback()
        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager ?: return
        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) = emitNetworkSnapshot()
            override fun onLost(network: Network) = emitNetworkSnapshot()
            override fun onCapabilitiesChanged(network: Network, networkCapabilities: NetworkCapabilities) {
                emitNetworkSnapshot()
            }
        }
        try {
            cm.registerDefaultNetworkCallback(callback)
            networkCallback = callback
        } catch (_: Exception) {
            networkCallback = null
        }
    }

    private fun unregisterNetworkCallback() {
        val cb = networkCallback ?: return
        networkCallback = null
        try {
            val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            cm?.unregisterNetworkCallback(cb)
        } catch (_: Exception) {
        }
    }

    private fun emitNetworkSnapshot() {
        val snapshot = readNetworkSnapshot()
        mainHandler.post {
            networkEventSink?.success(snapshot)
        }
    }

    private fun queryAudioTracks(): List<Map<String, Any?>> {
        val trackList = mutableListOf<Map<String, Any?>>()
        val contentResolver = applicationContext.contentResolver

        val collection: Uri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL)
        } else {
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        }

        val projection = arrayOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.DISPLAY_NAME,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.ALBUM,
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.DATA,
            MediaStore.Audio.Media.SIZE,
            MediaStore.Audio.Media.DATE_MODIFIED,
            MediaStore.Audio.Media.MIME_TYPE,
            MediaStore.Audio.Media.YEAR,
            MediaStore.Audio.Media.TRACK,
            MediaStore.Audio.Media.ALBUM_ID
        )

        // Select music tracks >= 5s (to skip UI/ringtones), excluding ringtones,
        // notifications, and alarms, while allowing raw .aac streams whose duration
        // MediaStore may report as 0.
        val selection =
            "${MediaStore.Audio.Media.IS_MUSIC} != 0 AND " +
                "${MediaStore.Audio.Media.IS_RINGTONE} == 0 AND " +
                "${MediaStore.Audio.Media.IS_NOTIFICATION} == 0 AND " +
                "${MediaStore.Audio.Media.IS_ALARM} == 0 AND (" +
                "${MediaStore.Audio.Media.DURATION} >= 5000 OR " +
                "${MediaStore.Audio.Media.DISPLAY_NAME} LIKE '%.aac' OR " +
                "${MediaStore.Audio.Media.DATA} LIKE '%.aac')"
        val sortOrder = "${MediaStore.Audio.Media.TITLE} COLLATE NOCASE ASC"

        contentResolver.query(collection, projection, selection, null, sortOrder)?.use { cursor ->
            val idCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
            val titleCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.TITLE)
            val displayNameCol = cursor.getColumnIndex(MediaStore.Audio.Media.DISPLAY_NAME)
            val artistCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ARTIST)
            val albumCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM)
            val durationCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION)
            val dataCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DATA)
            val sizeCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.SIZE)
            val dateModCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DATE_MODIFIED)
            val mimeCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.MIME_TYPE)
            val yearCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.YEAR)
            val trackCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.TRACK)
            val albumIdCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM_ID)

            while (cursor.moveToNext()) {
                val data = cursor.getString(dataCol) ?: ""
                if (isNonMusicPath(data)) {
                    continue
                }
                val id = cursor.getLong(idCol)
                val contentUri = ContentUris.withAppendedId(collection, id).toString()
                val displayName = if (displayNameCol >= 0) cursor.getString(displayNameCol) ?: "" else ""
                val title = cursor.getString(titleCol) ?: ""
                val artist = cursor.getString(artistCol)
                val album = cursor.getString(albumCol)
                val duration = cursor.getLong(durationCol)
                val size = cursor.getLong(sizeCol)
                val dateModified = cursor.getLong(dateModCol)
                val mimeType = cursor.getString(mimeCol)
                val year = cursor.getInt(yearCol)
                val trackNumber = cursor.getInt(trackCol)
                val albumId = cursor.getLong(albumIdCol)

                val trackMap = mapOf(
                    "id" to id.toString(),
                    "contentUri" to contentUri,
                    "filePath" to data,
                    "displayName" to displayName,
                    "title" to title,
                    "artist" to artist,
                    "album" to album,
                    "duration" to duration,
                    "size" to size,
                    "dateModified" to dateModified,
                    "mimeType" to mimeType,
                    "year" to year,
                    "trackNumber" to trackNumber,
                    "albumId" to albumId.toString()
                )
                trackList.add(trackMap)
            }
        }

        return trackList
    }

    private fun isNonMusicPath(path: String): Boolean {
        if (path.isEmpty()) return false
        val lower = path.lowercase().replace('\\', '/')
        return lower.contains("whatsapp") ||
                lower.contains("telegram") ||
                lower.contains("callrecordings") ||
                lower.contains("call recordings") ||
                lower.contains("call_recordings") ||
                lower.contains("voice recorder") ||
                lower.contains("voicerecorder") ||
                lower.contains("soundrecorder") ||
                lower.contains("voice notes") ||
                lower.contains("voicenotes") ||
                lower.contains("/calls/") ||
                lower.contains("/recordings/call") ||
                lower.contains("/ringtones/") ||
                lower.contains("/notifications/") ||
                lower.contains("/alarms/") ||
                lower.contains("/ui/") ||
                lower.contains("/.nomedia") ||
                lower.contains("/.")
    }

    private fun parseHttpsUri(raw: String): Uri? {
        return try {
            val parsed = Uri.parse(raw)
            if (parsed.scheme == "https" && !parsed.host.isNullOrEmpty()) parsed else null
        } catch (_: Exception) {
            null
        }
    }
}
