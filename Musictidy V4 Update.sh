#!/usr/bin/env bash
set -e

echo "Pulling latest changes from GitHub..."
git pull || true

mkdir -p gradle
mkdir -p app/src/main/java/com/example/musictidy/data
mkdir -p app/src/main/java/com/example/musictidy/ui/theme

cat << 'MUSICTIDY_V4_EOF' > "app/build.gradle.kts"
plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.android)
    alias(libs.plugins.kotlin.compose)
}

android {
    namespace = "com.example.musictidy"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.example.musictidy"
        minSdk = 24
        targetSdk = 35
        versionCode = 3
        versionName = "3.0.0"
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }

    buildFeatures {
        compose = true
    }

    packaging {
        resources {
            excludes += "/META-INF/{AL2.0,LGPL2.1}"
        }
    }
}

dependencies {
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.lifecycle.runtime.ktx)
    implementation(libs.androidx.lifecycle.viewmodel.compose)
    implementation(libs.androidx.activity.compose)
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.ui)
    implementation(libs.androidx.ui.graphics)
    implementation(libs.androidx.ui.tooling.preview)
    implementation(libs.androidx.material3)
    implementation(libs.androidx.material.icons.extended)
    implementation(libs.kotlinx.coroutines.android)
    implementation(libs.androidx.media3.exoplayer)
    implementation(libs.androidx.media3.session)

    debugImplementation(libs.androidx.ui.tooling)
}
MUSICTIDY_V4_EOF

cat << 'MUSICTIDY_V4_EOF' > "app/src/main/AndroidManifest.xml"
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:tools="http://schemas.android.com/tools">

    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.WAKE_LOCK" />
    <uses-permission android:name="android.permission.READ_MEDIA_AUDIO" />
    <uses-permission
        android:name="android.permission.READ_EXTERNAL_STORAGE"
        android:maxSdkVersion="32" />
    <uses-permission
        android:name="android.permission.WRITE_EXTERNAL_STORAGE"
        android:maxSdkVersion="29" />
    <uses-permission
        android:name="android.permission.MANAGE_EXTERNAL_STORAGE"
        tools:ignore="ScopedStorage" />

    <application
        android:allowBackup="true"
        android:label="@string/app_name"
        android:supportsRtl="true"
        android:theme="@style/Theme.MusicTidy"
        android:requestLegacyExternalStorage="true">

        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:theme="@style/Theme.MusicTidy">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
    </application>
</manifest>
MUSICTIDY_V4_EOF

cat << 'MUSICTIDY_V4_EOF' > "app/src/main/java/com/example/musictidy/MainActivity.kt"
package com.example.musictidy

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.core.view.WindowCompat
import com.example.musictidy.ui.MainScreen
import com.example.musictidy.ui.MainViewModel
import com.example.musictidy.ui.theme.MusicTidyTheme

class MainActivity : ComponentActivity() {

    private val viewModel: MainViewModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        WindowCompat.getInsetsController(window, window.decorView).isAppearanceLightStatusBars = false
        setContent {
            MusicTidyTheme {
                MainScreen(viewModel = viewModel)
            }
        }
    }

    override fun onResume() {
        super.onResume()
        viewModel.refreshPermissionState()
    }
}
MUSICTIDY_V4_EOF

cat << 'MUSICTIDY_V4_EOF' > "app/src/main/java/com/example/musictidy/data/LibraryCacheStore.kt"
package com.example.musictidy.data

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/**
 * Persists the scanned music library on disk so opening the app loads instantly
 * without rescanning every time.
 */
class LibraryCacheStore(context: Context) {

    private val cacheFile = File(context.filesDir, "library_cache.json")

    @Synchronized
    fun load(): List<TrackItem> {
        if (!cacheFile.exists() || cacheFile.length() == 0L) return emptyList()
        return runCatching {
            val arr = JSONArray(cacheFile.readText(Charsets.UTF_8))
            buildList {
                for (i in 0 until arr.length()) {
                    val obj = arr.optJSONObject(i) ?: continue
                    val path = obj.optString("path"); if (path.isBlank()) continue
                    add(
                        TrackItem(
                            path = path,
                            name = obj.optString("name"),
                            folderPath = obj.optString("folderPath"),
                            folderName = obj.optString("folderName"),
                            sizeBytes = obj.optLong("sizeBytes", 0L),
                            durationMs = obj.optLong("durationMs", 0L),
                            title = obj.optString("title"),
                            artist = obj.optString("artist", "Unknown Artist"),
                            album = obj.optString("album", "Unknown Album"),
                            trackNumber = if (obj.has("trackNumber") && !obj.isNull("trackNumber")) obj.optInt("trackNumber") else null,
                            dateAddedMs = obj.optLong("dateAddedMs", 0L),
                            lastPlayedMs = obj.optLong("lastPlayedMs", 0L),
                            playCount = obj.optInt("playCount", 0)
                        )
                    )
                }
            }
        }.getOrDefault(emptyList())
    }

    @Synchronized
    fun save(tracks: List<TrackItem>) {
        runCatching {
            val arr = JSONArray()
            tracks.forEach { t ->
                arr.put(
                    JSONObject().apply {
                        put("path", t.path)
                        put("name", t.name)
                        put("folderPath", t.folderPath)
                        put("folderName", t.folderName)
                        put("sizeBytes", t.sizeBytes)
                        put("durationMs", t.durationMs)
                        put("title", t.title)
                        put("artist", t.artist)
                        put("album", t.album)
                        if (t.trackNumber != null) put("trackNumber", t.trackNumber)
                        put("dateAddedMs", t.dateAddedMs)
                        put("lastPlayedMs", t.lastPlayedMs)
                        put("playCount", t.playCount)
                    }
                )
            }
            cacheFile.writeText(arr.toString(), Charsets.UTF_8)
        }
    }
}
MUSICTIDY_V4_EOF

cat << 'MUSICTIDY_V4_EOF' > "app/src/main/java/com/example/musictidy/data/LyricsRepository.kt"
package com.example.musictidy.data

import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder

class LyricsRepository(private val context: Context) {

    private val lrcLineRegex = Regex("\\[(\\d+):(\\d+(?:\\.\\d+)?)\\](.*)")

    suspend fun getLyrics(track: TrackItem, forceRefresh: Boolean = false): LyricsPayload? =
        withContext(Dispatchers.IO) {
            val sidecarLrc = File(track.file.parentFile, "${track.file.nameWithoutExtension}.lrc")
            val cacheFile = File(
                File(context.filesDir, "lyrics_cache").apply { mkdirs() },
                "${track.path.hashCode().toUInt()}.json"
            )

            if (!forceRefresh) {
                if (sidecarLrc.exists() && sidecarLrc.length() > 0L) {
                    val text = runCatching { sidecarLrc.readText(Charsets.UTF_8) }.getOrNull()
                    if (!text.isNullOrBlank()) {
                        val parsed = parseLrc(text)
                        if (parsed.isNotEmpty()) {
                            return@withContext LyricsPayload(syncedLines = parsed, source = "Local .lrc")
                        }
                    }
                }
                if (cacheFile.exists() && cacheFile.length() > 0L) {
                    val cached = runCatching {
                        val obj = JSONObject(cacheFile.readText(Charsets.UTF_8))
                        val synced = obj.optString("syncedLyrics")
                        val plain = obj.optString("plainLyrics").takeIf { it.isNotBlank() }
                        val mTitle = obj.optString("trackName").takeIf { it.isNotBlank() }
                        val mArtist = obj.optString("artistName").takeIf { it.isNotBlank() }
                        val mAlbum = obj.optString("albumName").takeIf { it.isNotBlank() }
                        val lines = if (synced.isNotBlank()) parseLrc(synced) else emptyList()
                        if (lines.isNotEmpty() || plain != null) {
                            LyricsPayload(
                                syncedLines = lines,
                                plainText = plain,
                                source = "Cached",
                                matchedTitle = mTitle,
                                matchedArtist = mArtist,
                                matchedAlbum = mAlbum
                            )
                        } else null
                    }.getOrNull()
                    if (cached != null) return@withContext cached
                }
            }

            // 1. Exact lookup via LRCLIB /api/get
            val remoteObj = fetchExact(track) ?: fetchSearchFallback(track) ?: return@withContext null
            val syncedRaw = remoteObj.optString("syncedLyrics").takeIf { it.isNotBlank() }
            val plainRaw = remoteObj.optString("plainLyrics").takeIf { it.isNotBlank() }
            val mTitle = remoteObj.optString("trackName").takeIf { it.isNotBlank() }
            val mArtist = remoteObj.optString("artistName").takeIf { it.isNotBlank() }
            val mAlbum = remoteObj.optString("albumName").takeIf { it.isNotBlank() }

            if (syncedRaw == null && plainRaw == null) return@withContext null

            // Cache lyrics + matched metadata for offline use
            runCatching {
                cacheFile.writeText(
                    JSONObject().apply {
                        put("syncedLyrics", syncedRaw ?: "")
                        put("plainLyrics", plainRaw ?: "")
                        put("trackName", mTitle ?: "")
                        put("artistName", mArtist ?: "")
                        put("albumName", mAlbum ?: "")
                    }.toString(),
                    Charsets.UTF_8
                )
            }
            if (syncedRaw != null) {
                runCatching { sidecarLrc.writeText(syncedRaw, Charsets.UTF_8) }
            }

            LyricsPayload(
                syncedLines = syncedRaw?.let(::parseLrc) ?: emptyList(),
                plainText = plainRaw,
                source = "LRCLIB",
                matchedTitle = mTitle,
                matchedArtist = mArtist,
                matchedAlbum = mAlbum
            )
        }

    private fun fetchExact(track: TrackItem): JSONObject? = runCatching {
        val artist = URLEncoder.encode(track.artist, "UTF-8")
        val title = URLEncoder.encode(track.title, "UTF-8")
        val album = URLEncoder.encode(track.album, "UTF-8")
        val durationSec = (track.durationMs / 1000L).coerceAtLeast(0L)
        val url = "https://lrclib.net/api/get?artist_name=$artist&track_name=$title&album_name=$album&duration=$durationSec"
        val body = httpGet(url) ?: return@runCatching null
        JSONObject(body)
    }.getOrNull()

    private fun fetchSearchFallback(track: TrackItem): JSONObject? = runCatching {
        val queryText = if (track.artist.equals("Unknown Artist", ignoreCase = true)) {
            track.title
        } else {
            "${track.artist} ${track.title}"
        }
        val q = URLEncoder.encode(queryText, "UTF-8")
        val body = httpGet("https://lrclib.net/api/search?q=$q") ?: return@runCatching null
        val arr = JSONArray(body)
        if (arr.length() == 0) return@runCatching null
        // Prefer first result that has syncedLyrics
        for (i in 0 until arr.length()) {
            val obj = arr.optJSONObject(i) ?: continue
            if (obj.optString("syncedLyrics").isNotBlank()) return@runCatching obj
        }
        arr.optJSONObject(0)
    }.getOrNull()

    private fun httpGet(urlString: String): String? {
        val conn = (URL(urlString).openConnection() as HttpURLConnection).apply {
            requestMethod = "GET"
            connectTimeout = 8000
            readTimeout = 8000
            setRequestProperty("User-Agent", "MusicTidyAndroid/2.0 (personal player)")
        }
        return try {
            if (conn.responseCode in 200..299) {
                conn.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
            } else null
        } finally {
            conn.disconnect()
        }
    }

    private fun parseLrc(raw: String): List<LyricLine> {
        val lines = mutableListOf<LyricLine>()
        for (line in raw.lineSequence()) {
            val match = lrcLineRegex.matchEntire(line.trim()) ?: continue
            val mins = match.groupValues[1].toLongOrNull() ?: continue
            val secs = match.groupValues[2].toDoubleOrNull() ?: continue
            val text = match.groupValues[3].trim()
            if (text.isEmpty()) continue
            val ms = mins * 60_000L + (secs * 1000.0).toLong()
            lines.add(LyricLine(timeMs = ms, text = text))
        }
        return lines.sortedBy { it.timeMs }
    }
}
MUSICTIDY_V4_EOF

cat << 'MUSICTIDY_V4_EOF' > "app/src/main/java/com/example/musictidy/data/MusicModels.kt"
package com.example.musictidy.data

import java.io.File

enum class RenamePattern(val label: String) {
    ARTIST_TITLE("Artist - Title"),
    TRACK_TITLE("Track - Title"),
    ARTIST_ALBUM_TITLE("Artist - Album - Title")
}

enum class LibraryCategory(val label: String) {
    HOME("Library"),
    ALL_SONGS("All Songs"),
    FOLDERS("Folders"),
    ALBUMS("Albums"),
    ARTISTS("Artists"),
    PLAYLISTS("Playlists"),
    RECENTLY_PLAYED("Recently Played"),
    RECENTLY_ADDED("Recently Added")
}

data class TrackItem(
    val path: String,
    val name: String,
    val folderPath: String,
    val folderName: String,
    val sizeBytes: Long,
    val durationMs: Long,
    val title: String,
    val artist: String,
    val album: String,
    val trackNumber: Int?,
    val dateAddedMs: Long = 0L,
    val lastPlayedMs: Long = 0L,
    val playCount: Int = 0
) {
    val file: File get() = File(path)
    val extension: String get() = file.extension.lowercase().ifBlank { "mp3" }
    val formatBadge: String get() = extension.uppercase()
}

data class TrackGroup(
    val key: String,
    val title: String,
    val subtitle: String,
    val representativeTrackPath: String,
    val tracks: List<TrackItem>,
    val isFolder: Boolean = false
)

data class TagOverride(
    val title: String,
    val artist: String,
    val album: String,
    val trackNumber: Int?
)

data class OrganizeChange(
    val track: TrackItem,
    val targetPath: String,
    val selected: Boolean = true
) {
    val targetName: String get() = File(targetPath).name
}

data class DuplicateGroup(
    val id: String,
    val reason: String,
    val tracks: List<TrackItem>,
    val keepPath: String,
    val deletePaths: Set<String>
)

data class LyricLine(
    val timeMs: Long,
    val text: String
)

data class LyricsPayload(
    val syncedLines: List<LyricLine> = emptyList(),
    val plainText: String? = null,
    val source: String = "LRCLIB",
    val matchedTitle: String? = null,
    val matchedArtist: String? = null,
    val matchedAlbum: String? = null
) {
    val hasSynced: Boolean get() = syncedLines.isNotEmpty()
    val hasAny: Boolean get() = hasSynced || !plainText.isNullOrBlank()
    val hasMatchedTags: Boolean
        get() = !matchedTitle.isNullOrBlank() || !matchedArtist.isNullOrBlank() || !matchedAlbum.isNullOrBlank()
}

data class Playlist(
    val id: String,
    val name: String,
    val trackPaths: List<String> = emptyList()
)
MUSICTIDY_V4_EOF

cat << 'MUSICTIDY_V4_EOF' > "app/src/main/java/com/example/musictidy/data/MusicRepository.kt"
package com.example.musictidy.data

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import android.media.MediaScannerConnection
import android.os.Environment
import android.util.LruCache
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import java.io.FileInputStream
import java.security.MessageDigest
import kotlin.math.abs

class MusicRepository(private val context: Context) {

    private val audioExtensions = setOf("mp3", "m4a", "flac", "wav", "ogg", "opus", "aac", "wma")
    private val overrideStore = TagOverrideStore(context)
    private val cacheStore = LibraryCacheStore(context)

    private val artCache = object : LruCache<String, Bitmap>(80) {}

    fun loadCachedLibrary(): List<TrackItem> = cacheStore.load()

    fun saveCachedLibrary(tracks: List<TrackItem>) = cacheStore.save(tracks)

    suspend fun scanAllMusic(
        existingTracks: List<TrackItem>,
        onProgress: (scannedCount: Int) -> Unit
    ): List<TrackItem> = withContext(Dispatchers.IO) {
        val root = Environment.getExternalStorageDirectory()
        val found = mutableListOf<File>()
        val overrides = overrideStore.loadAll()
        val statsByPath = existingTracks.associateBy { it.path }

        collectAudioFiles(root, found)

        val tracks = mutableListOf<TrackItem>()
        val retriever = MediaMetadataRetriever()
        try {
            found.forEachIndexed { index, file ->
                val prev = statsByPath[file.absolutePath]
                val track = readTrackMetadata(file, retriever, overrides[file.absolutePath], prev)
                if (track != null) tracks.add(track)
                if (index % 10 == 0 || index == found.lastIndex) {
                    onProgress(index + 1)
                }
            }
        } finally {
            runCatching { retriever.release() }
        }
        val sorted = tracks.sortedBy { it.title.lowercase() }
        cacheStore.save(sorted)
        sorted
    }

    suspend fun loadAlbumArt(path: String, maxSizePx: Int = 360): Bitmap? = withContext(Dispatchers.IO) {
        val cacheKey = "${path}_$maxSizePx"
        artCache.get(cacheKey)?.let { return@withContext it }

        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(path)
            val bytes = retriever.embeddedPicture ?: return@withContext null
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
            var sample = 1
            while (bounds.outWidth / sample > maxSizePx * 2 || bounds.outHeight / sample > maxSizePx * 2) {
                sample *= 2
            }
            val opts = BitmapFactory.Options().apply { inSampleSize = sample }
            val bmp = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, opts)
            if (bmp != null) artCache.put(cacheKey, bmp)
            bmp
        } catch (_: Exception) {
            null
        } finally {
            runCatching { retriever.release() }
        }
    }

    suspend fun editTrack(
        track: TrackItem,
        newBaseFileName: String,
        newFolderName: String,
        newTitle: String,
        newArtist: String,
        newAlbum: String,
        newTrackNumber: Int?
    ): Result<TrackItem> = withContext(Dispatchers.IO) {
        runCatching {
            val cleanBase = sanitizeSegment(newBaseFileName).ifBlank { track.file.nameWithoutExtension }
            val cleanFolder = sanitizeSegment(newFolderName).ifBlank { track.folderName }
            val currentFile = track.file
            val currentParent = currentFile.parentFile ?: Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC)
            val targetParent = if (cleanFolder != currentParent.name && currentParent.parentFile != null) {
                File(currentParent.parentFile, cleanFolder).apply { mkdirs() }
            } else {
                currentParent
            }
            val targetFile = File(targetParent, "$cleanBase.${track.extension}")

            var finalFile = currentFile
            if (targetFile.absolutePath != currentFile.absolutePath) {
                require(!targetFile.exists()) { "A file named '${targetFile.name}' already exists in $cleanFolder." }
                val moved = currentFile.renameTo(targetFile) || run {
                    currentFile.copyTo(targetFile, overwrite = false)
                    currentFile.delete()
                }
                require(moved) { "Could not rename/move file on storage." }
                finalFile = targetFile

                val oldLrc = File(currentParent, "${currentFile.nameWithoutExtension}.lrc")
                if (oldLrc.exists()) {
                    oldLrc.renameTo(File(targetParent, "$cleanBase.lrc"))
                }

                overrideStore.moveKey(currentFile.absolutePath, finalFile.absolutePath)
                MediaScannerConnection.scanFile(
                    context,
                    arrayOf(currentFile.absolutePath, finalFile.absolutePath),
                    null,
                    null
                )
            }

            val cleanTitle = newTitle.trim().ifBlank { finalFile.nameWithoutExtension }
            val cleanArtist = newArtist.trim().ifBlank { "Unknown Artist" }
            val cleanAlbum = newAlbum.trim().ifBlank { "Unknown Album" }

            overrideStore.saveOverride(
                finalFile.absolutePath,
                TagOverride(
                    title = cleanTitle,
                    artist = cleanArtist,
                    album = cleanAlbum,
                    trackNumber = newTrackNumber
                )
            )

            track.copy(
                path = finalFile.absolutePath,
                name = finalFile.name,
                folderPath = finalFile.parentFile?.absolutePath ?: track.folderPath,
                folderName = finalFile.parentFile?.name ?: cleanFolder,
                title = cleanTitle,
                artist = cleanArtist,
                album = cleanAlbum,
                trackNumber = newTrackNumber
            )
        }
    }

    suspend fun renameFolder(
        folderPath: String,
        newFolderName: String,
        allTracks: List<TrackItem>
    ): Result<List<TrackItem>> = withContext(Dispatchers.IO) {
        runCatching {
            val cleanName = sanitizeSegment(newFolderName)
            val srcDir = File(folderPath)
            require(srcDir.exists() && srcDir.isDirectory) { "Folder not found." }
            val parent = srcDir.parentFile ?: error("Cannot rename root folder.")
            val dstDir = File(parent, cleanName)
            if (dstDir.absolutePath == srcDir.absolutePath) return@runCatching allTracks
            require(!dstDir.exists()) { "A folder named '$cleanName' already exists." }
            val ok = srcDir.renameTo(dstDir)
            require(ok) { "Could not rename folder." }

            val prefix = srcDir.absolutePath + File.separator
            val updated = allTracks.map { t ->
                if (t.path.startsWith(prefix)) {
                    val rel = t.path.removePrefix(prefix)
                    val newPath = File(dstDir, rel).absolutePath
                    overrideStore.moveKey(t.path, newPath)
                    t.copy(
                        path = newPath,
                        folderPath = File(newPath).parentFile?.absolutePath ?: dstDir.absolutePath,
                        folderName = File(newPath).parentFile?.name ?: cleanName
                    )
                } else t
            }
            cacheStore.save(updated)
            MediaScannerConnection.scanFile(context, arrayOf(srcDir.absolutePath, dstDir.absolutePath), null, null)
            updated
        }
    }

    suspend fun batchEditTracks(
        tracks: List<TrackItem>,
        newTitle: String?,
        newArtist: String?,
        newAlbum: String?,
        newFolderName: String?,
        removeWords: String?
    ): Triple<List<TrackItem>, Int, String?> = withContext(Dispatchers.IO) {
        val cleanNewTitle = newTitle?.trim()?.takeIf { it.isNotEmpty() }
        val cleanNewArtist = newArtist?.trim()?.takeIf { it.isNotEmpty() }
        val cleanNewAlbum = newAlbum?.trim()?.takeIf { it.isNotEmpty() }
        val cleanNewFolder = newFolderName?.trim()?.takeIf { it.isNotEmpty() }?.let(::sanitizeSegment)
        val stripTerms = removeWords
            ?.split(",")
            ?.map { it.trim() }
            ?.filter { it.isNotEmpty() }
            ?: emptyList()

        val updatedList = mutableListOf<TrackItem>()
        var changedCount = 0
        var lastError: String? = null

        for (track in tracks) {
            var title = cleanNewTitle ?: track.title
            var artist = cleanNewArtist ?: track.artist
            var album = cleanNewAlbum ?: track.album
            var fileNameNoExt = track.file.nameWithoutExtension

            if (stripTerms.isNotEmpty()) {
                title = stripWords(title, stripTerms).ifBlank { title }
                artist = stripWords(artist, stripTerms).ifBlank { artist }
                album = stripWords(album, stripTerms).ifBlank { album }
                fileNameNoExt = stripWords(fileNameNoExt, stripTerms).ifBlank { fileNameNoExt }
            }

            // Always persist tag overrides first so Artist/Title/Album ALWAYS update
            // even if a file rename or folder move isn't needed or hits a storage quirk.
            val currentFile = track.file
            var finalFile = currentFile
            val wantFolderMove = cleanNewFolder != null && cleanNewFolder != currentFile.parentFile?.name
            val wantFileRename = stripTerms.isNotEmpty() && fileNameNoExt != currentFile.nameWithoutExtension

            if (wantFolderMove || wantFileRename) {
                try {
                    val currentParent = currentFile.parentFile
                        ?: Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC)
                    val targetParent = if (wantFolderMove && currentParent.parentFile != null) {
                        File(currentParent.parentFile, cleanNewFolder!!).apply { mkdirs() }
                    } else {
                        currentParent
                    }
                    var candidate = File(targetParent, "$fileNameNoExt.${track.extension}")
                    var counter = 1
                    while (candidate.absolutePath != currentFile.absolutePath && candidate.exists()) {
                        candidate = File(targetParent, "$fileNameNoExt ($counter).${track.extension}")
                        counter++
                    }
                    if (candidate.absolutePath != currentFile.absolutePath) {
                        val moved = currentFile.renameTo(candidate) || run {
                            currentFile.copyTo(candidate, overwrite = false)
                            currentFile.delete()
                        }
                        if (moved) {
                            finalFile = candidate
                            val oldLrc = File(currentParent, "${currentFile.nameWithoutExtension}.lrc")
                            if (oldLrc.exists()) {
                                oldLrc.renameTo(File(targetParent, "${candidate.nameWithoutExtension}.lrc"))
                            }
                            overrideStore.moveKey(currentFile.absolutePath, finalFile.absolutePath)
                            MediaScannerConnection.scanFile(
                                context,
                                arrayOf(currentFile.absolutePath, finalFile.absolutePath),
                                null,
                                null
                            )
                        } else {
                            lastError = "Tags saved; could not move ${currentFile.name}"
                        }
                    }
                } catch (e: Exception) {
                    lastError = "Tags saved; file move skipped (${e.message})"
                }
            }

            val finalTitle = title.trim().ifBlank { finalFile.nameWithoutExtension }
            val finalArtist = artist.trim().ifBlank { "Unknown Artist" }
            val finalAlbum = album.trim().ifBlank { "Unknown Album" }

            overrideStore.saveOverride(
                finalFile.absolutePath,
                TagOverride(
                    title = finalTitle,
                    artist = finalArtist,
                    album = finalAlbum,
                    trackNumber = track.trackNumber
                )
            )

            updatedList.add(
                track.copy(
                    path = finalFile.absolutePath,
                    name = finalFile.name,
                    folderPath = finalFile.parentFile?.absolutePath ?: track.folderPath,
                    folderName = finalFile.parentFile?.name ?: track.folderName,
                    title = finalTitle,
                    artist = finalArtist,
                    album = finalAlbum
                )
            )
            changedCount++
        }
        Triple(updatedList, changedCount, lastError)
    }

    private fun stripWords(input: String, terms: List<String>): String {
        var out = input
        for (term in terms) {
            out = out.replace(Regex(Regex.escape(term), RegexOption.IGNORE_CASE), "")
        }
        return out
            .replace(Regex("\\(\\s*\\)|\\[\\s*\\]"), "")
            .replace(Regex("\\s+"), " ")
            .trim()
            .trim('-', '_', '.')
            .trim()
    }

    private fun collectAudioFiles(dir: File, out: MutableList<File>) {
        if (!dir.exists() || !dir.canRead()) return
        val name = dir.name
        if (name.startsWith(".") || name.equals("Android", ignoreCase = true)) return

        val children = dir.listFiles() ?: return
        for (child in children) {
            if (child.isDirectory) {
                collectAudioFiles(child, out)
            } else if (child.isFile && child.length() > 0L) {
                if (child.extension.lowercase() in audioExtensions) {
                    out.add(child)
                }
            }
        }
    }

    private fun readTrackMetadata(
        file: File,
        retriever: MediaMetadataRetriever,
        override: TagOverride?,
        previous: TrackItem?
    ): TrackItem? {
        var title = file.nameWithoutExtension.trim()
        var artist = "Unknown Artist"
        var album = "Unknown Album"
        var durationMs = 0L
        var trackNumber: Int? = null

        try {
            retriever.setDataSource(file.absolutePath)
            retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_TITLE)
                ?.trim()?.takeIf { it.isNotEmpty() }?.let { title = it }
            retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ARTIST)
                ?.trim()?.takeIf { it.isNotEmpty() }?.let { artist = it }
            retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ALBUM)
                ?.trim()?.takeIf { it.isNotEmpty() }?.let { album = it }
            retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                ?.toLongOrNull()?.let { durationMs = it }
            retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_CD_TRACK_NUMBER)
                ?.substringBefore("/")?.trim()?.toIntOrNull()?.let { trackNumber = it }
        } catch (_: Exception) {
            // Fall back to filename
        }

        if (override != null) {
            if (override.title.isNotBlank()) title = override.title
            if (override.artist.isNotBlank()) artist = override.artist
            if (override.album.isNotBlank()) album = override.album
            if (override.trackNumber != null) trackNumber = override.trackNumber
        }

        val parent = file.parentFile
        return TrackItem(
            path = file.absolutePath,
            name = file.name,
            folderPath = parent?.absolutePath ?: "",
            folderName = parent?.name ?: "Music",
            sizeBytes = file.length(),
            durationMs = durationMs,
            title = title,
            artist = artist,
            album = album,
            trackNumber = trackNumber,
            dateAddedMs = file.lastModified(),
            lastPlayedMs = previous?.lastPlayedMs ?: 0L,
            playCount = previous?.playCount ?: 0
        )
    }

    fun buildOrganizePlan(
        tracks: List<TrackItem>,
        pattern: RenamePattern,
        organizeIntoFolders: Boolean
    ): List<OrganizeChange> {
        val musicRoot = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC)
        val reservedPaths = mutableSetOf<String>()
        val changes = mutableListOf<OrganizeChange>()

        for (track in tracks) {
            val safeArtist = sanitizeSegment(track.artist)
            val safeAlbum = sanitizeSegment(track.album)
            val safeTitle = sanitizeSegment(track.title)
            val trackPrefix = track.trackNumber?.let { String.format("%02d - ", it) } ?: ""

            val baseName = when (pattern) {
                RenamePattern.ARTIST_TITLE -> "$safeArtist - $safeTitle"
                RenamePattern.TRACK_TITLE -> "$trackPrefix$safeTitle"
                RenamePattern.ARTIST_ALBUM_TITLE -> "$safeArtist - $safeAlbum - $safeTitle"
            }

            val targetDir = if (organizeIntoFolders) {
                File(File(musicRoot, safeArtist), safeAlbum)
            } else {
                track.file.parentFile ?: musicRoot
            }

            var candidate = File(targetDir, "$baseName.${track.extension}")
            var counter = 1
            while (
                candidate.absolutePath != track.path &&
                (candidate.exists() || candidate.absolutePath in reservedPaths)
            ) {
                candidate = File(targetDir, "$baseName ($counter).${track.extension}")
                counter++
            }
            reservedPaths.add(candidate.absolutePath)

            if (candidate.absolutePath != track.path) {
                changes.add(OrganizeChange(track = track, targetPath = candidate.absolutePath))
            }
        }
        return changes
    }

    suspend fun applyOrganizePlan(changes: List<OrganizeChange>): Pair<Int, Int> = withContext(Dispatchers.IO) {
        var moved = 0
        var failed = 0
        val toScan = mutableListOf<String>()

        for (change in changes.filter { it.selected }) {
            val src = change.track.file
            val dst = File(change.targetPath)
            if (!src.exists()) {
                failed++
                continue
            }
            try {
                dst.parentFile?.mkdirs()
                val ok = src.renameTo(dst) || run {
                    src.copyTo(dst, overwrite = false)
                    src.delete()
                }
                if (ok) {
                    moved++
                    val oldLrc = File(src.parentFile, "${src.nameWithoutExtension}.lrc")
                    if (oldLrc.exists()) oldLrc.renameTo(File(dst.parentFile, "${dst.nameWithoutExtension}.lrc"))
                    overrideStore.moveKey(src.absolutePath, dst.absolutePath)
                    toScan.add(src.absolutePath)
                    toScan.add(dst.absolutePath)
                } else failed++
            } catch (_: Exception) {
                failed++
            }
        }
        if (toScan.isNotEmpty()) {
            MediaScannerConnection.scanFile(context, toScan.toTypedArray(), null, null)
        }
        moved to failed
    }

    suspend fun findDuplicates(
        tracks: List<TrackItem>,
        includeSimilarByTags: Boolean
    ): List<DuplicateGroup> = withContext(Dispatchers.IO) {
        val groups = mutableListOf<DuplicateGroup>()
        val usedPaths = mutableSetOf<String>()

        val bySize = tracks.groupBy { it.sizeBytes }.filterValues { it.size > 1 }
        for ((_, sameSize) in bySize) {
            val byHash = sameSize.groupBy { sha256(it.file) }
                .filterKeys { it.isNotEmpty() }
                .filterValues { it.size > 1 }

            for ((hash, dupes) in byHash) {
                val sorted = dupes.sortedByDescending { it.sizeBytes }
                val keep = sorted.first()
                groups.add(
                    DuplicateGroup(
                        id = "exact_$hash",
                        reason = "Exact identical file",
                        tracks = sorted,
                        keepPath = keep.path,
                        deletePaths = sorted.drop(1).map { it.path }.toSet()
                    )
                )
                usedPaths.addAll(dupes.map { it.path })
            }
        }

        if (includeSimilarByTags) {
            val remaining = tracks.filter { it.path !in usedPaths }
            val byTagKey = remaining.groupBy {
                "${normalizeTag(it.artist)}|${normalizeTag(it.title)}"
            }.filterValues { it.size > 1 }

            for ((key, candidates) in byTagKey) {
                if (key.endsWith("|")) continue
                val refDuration = candidates.first().durationMs
                val similar = candidates.filter {
                    refDuration == 0L || it.durationMs == 0L || abs(it.durationMs - refDuration) <= 2000L
                }
                if (similar.size > 1) {
                    val sorted = similar.sortedByDescending { it.sizeBytes }
                    val keep = sorted.first()
                    groups.add(
                        DuplicateGroup(
                            id = "tag_$key",
                            reason = "Same Artist & Title (different size/format)",
                            tracks = sorted,
                            keepPath = keep.path,
                            deletePaths = sorted.drop(1).map { it.path }.toSet()
                        )
                    )
                }
            }
        }
        groups
    }

    suspend fun deleteFiles(paths: Collection<String>): Pair<Int, Int> = withContext(Dispatchers.IO) {
        var deleted = 0
        var failed = 0
        val deletedPaths = mutableListOf<String>()
        for (path in paths) {
            val file = File(path)
            if (!file.exists()) continue
            if (runCatching { file.delete() }.getOrDefault(false)) {
                deleted++
                deletedPaths.add(path)
                overrideStore.removeKey(path)
            } else failed++
        }
        if (deletedPaths.isNotEmpty()) {
            MediaScannerConnection.scanFile(context, deletedPaths.toTypedArray(), null, null)
        }
        deleted to failed
    }

    private fun sha256(file: File): String = runCatching {
        val digest = MessageDigest.getInstance("SHA-256")
        FileInputStream(file).use { fis ->
            val buf = ByteArray(16 * 1024)
            var read: Int
            while (fis.read(buf).also { read = it } != -1) {
                digest.update(buf, 0, read)
            }
        }
        digest.digest().joinToString("") { "%02x".format(it) }
    }.getOrDefault("")

    private fun normalizeTag(raw: String): String =
        raw.lowercase().replace(Regex("[^a-z0-9]"), "")

    private fun sanitizeSegment(raw: String): String =
        raw.replace(Regex("[\\/:*?\"<>|]"), "_")
            .replace(Regex("\\s+"), " ")
            .trim()
            .trim('.')
            .take(80)
            .ifBlank { "Unknown" }
}
MUSICTIDY_V4_EOF

cat << 'MUSICTIDY_V4_EOF' > "app/src/main/java/com/example/musictidy/data/PlaylistStore.kt"
package com.example.musictidy.data

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.UUID

class PlaylistStore(context: Context) {

    private val storeFile = File(context.filesDir, "playlists.json")

    @Synchronized
    fun loadAll(): List<Playlist> {
        if (!storeFile.exists() || storeFile.length() == 0L) return emptyList()
        return runCatching {
            val arr = JSONArray(storeFile.readText(Charsets.UTF_8))
            buildList {
                for (i in 0 until arr.length()) {
                    val obj = arr.optJSONObject(i) ?: continue
                    val id = obj.optString("id")
                    val name = obj.optString("name")
                    if (id.isBlank() || name.isBlank()) continue
                    val tracksArr = obj.optJSONArray("trackPaths") ?: JSONArray()
                    val paths = mutableListOf<String>()
                    for (j in 0 until tracksArr.length()) {
                        val p = tracksArr.optString(j)
                        if (p.isNotBlank()) paths.add(p)
                    }
                    add(Playlist(id = id, name = name, trackPaths = paths))
                }
            }
        }.getOrDefault(emptyList())
    }

    @Synchronized
    fun saveAll(playlists: List<Playlist>) {
        runCatching {
            val arr = JSONArray()
            playlists.forEach { pl ->
                arr.put(
                    JSONObject().apply {
                        put("id", pl.id)
                        put("name", pl.name)
                        put("trackPaths", JSONArray(pl.trackPaths))
                    }
                )
            }
            storeFile.writeText(arr.toString(), Charsets.UTF_8)
        }
    }

    fun newPlaylist(name: String, initialPaths: List<String> = emptyList()): Playlist =
        Playlist(
            id = UUID.randomUUID().toString(),
            name = name.trim(),
            trackPaths = initialPaths.distinct()
        )
}
MUSICTIDY_V4_EOF

cat << 'MUSICTIDY_V4_EOF' > "app/src/main/java/com/example/musictidy/data/TagOverrideStore.kt"
package com.example.musictidy.data

import android.content.Context
import org.json.JSONObject
import java.io.File

class TagOverrideStore(context: Context) {

    private val storeFile = File(context.filesDir, "tag_overrides.json")

    @Synchronized
    fun loadAll(): MutableMap<String, TagOverride> {
        if (!storeFile.exists()) return mutableMapOf()
        return runCatching {
            val root = JSONObject(storeFile.readText(Charsets.UTF_8))
            val map = mutableMapOf<String, TagOverride>()
            val keys = root.keys()
            while (keys.hasNext()) {
                val path = keys.next()
                val obj = root.optJSONObject(path) ?: continue
                map[path] = TagOverride(
                    title = obj.optString("title"),
                    artist = obj.optString("artist"),
                    album = obj.optString("album"),
                    trackNumber = if (obj.has("trackNumber") && !obj.isNull("trackNumber")) {
                        obj.optInt("trackNumber")
                    } else null
                )
            }
            map
        }.getOrDefault(mutableMapOf())
    }

    @Synchronized
    fun saveOverride(path: String, override: TagOverride) {
        val all = loadAll()
        all[path] = override
        persist(all)
    }

    @Synchronized
    fun moveKey(oldPath: String, newPath: String) {
        if (oldPath == newPath) return
        val all = loadAll()
        val existing = all.remove(oldPath) ?: return
        all[newPath] = existing
        persist(all)
    }

    @Synchronized
    fun removeKey(path: String) {
        val all = loadAll()
        if (all.remove(path) != null) persist(all)
    }

    private fun persist(all: Map<String, TagOverride>) {
        val root = JSONObject()
        all.forEach { (path, tag) ->
            root.put(
                path,
                JSONObject().apply {
                    put("title", tag.title)
                    put("artist", tag.artist)
                    put("album", tag.album)
                    if (tag.trackNumber != null) put("trackNumber", tag.trackNumber)
                }
            )
        }
        storeFile.writeText(root.toString(), Charsets.UTF_8)
    }
}
MUSICTIDY_V4_EOF

cat << 'MUSICTIDY_V4_EOF' > "app/src/main/java/com/example/musictidy/ui/MainScreen.kt"
package com.example.musictidy.ui

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Album
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.DriveFileMove
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.GridView
import androidx.compose.material.icons.filled.History
import androidx.compose.material.icons.filled.Lyrics
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.MusicNote
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.PlaylistAdd
import androidx.compose.material.icons.filled.QueueMusic
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Repeat
import androidx.compose.material.icons.filled.RepeatOne
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.SelectAll
import androidx.compose.material.icons.filled.Shuffle
import androidx.compose.material.icons.filled.SkipNext
import androidx.compose.material.icons.filled.SkipPrevious
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.media3.common.Player
import com.example.musictidy.data.LibraryCategory
import com.example.musictidy.data.RenamePattern
import com.example.musictidy.data.TrackGroup
import com.example.musictidy.data.Playlist
import com.example.musictidy.data.TrackItem
import com.example.musictidy.ui.theme.AccentAmber
import com.example.musictidy.ui.theme.AccentTeal
import com.example.musictidy.ui.theme.BadgeAlbums
import com.example.musictidy.ui.theme.BadgeAllSongs
import com.example.musictidy.ui.theme.BadgeArtists
import com.example.musictidy.ui.theme.BadgePlaylists
import com.example.musictidy.ui.theme.BadgeFolders
import com.example.musictidy.ui.theme.BadgeRecentAdded
import com.example.musictidy.ui.theme.BadgeRecentPlayed
import com.example.musictidy.ui.theme.BgBlack
import com.example.musictidy.ui.theme.SurfaceCard
import com.example.musictidy.ui.theme.SurfaceElevated
import com.example.musictidy.ui.theme.SurfaceMini

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun MainScreen(viewModel: MainViewModel) {
    val state by viewModel.uiState.collectAsState()
    val context = LocalContext.current
    var showDeleteConfirm by remember { mutableStateOf(false) }

    BackHandler {
        when {
            state.selectedTab == TidyTab.LIBRARY && state.libraryCategory != LibraryCategory.HOME ->
                viewModel.navigateLibraryBack()
            state.selectedTab != TidyTab.LIBRARY ->
                viewModel.onTabSelected(TidyTab.LIBRARY)
            else ->
                (context as? Activity)?.moveTaskToBack(true)
        }
    }

    val legacyPermLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions()
    ) {
        viewModel.refreshPermissionState()
    }

    state.editingTrack?.let { track ->
        EditTrackDialog(
            track = track,
            onDismiss = viewModel::dismissEditor,
            onSave = { baseName, folderName, title, artist, album, trackNum ->
                viewModel.saveTrackEdits(track, baseName, folderName, title, artist, album, trackNum)
            }
        )
    }

    state.renamingFolder?.let { group ->
        RenameFolderDialog(
            currentName = group.title,
            onDismiss = viewModel::dismissFolderRename,
            onSave = { newName -> viewModel.saveFolderRename(group, newName) }
        )
    }

    if (state.showCreatePlaylistDialog) {
        CreatePlaylistDialog(
            onDismiss = viewModel::dismissCreatePlaylistDialog,
            onCreate = viewModel::createPlaylist
        )
    }

    if (state.showAddToPlaylistDialog) {
        AddToPlaylistDialog(
            playlists = state.playlists,
            trackCount = state.pendingPlaylistPaths.size,
            onDismiss = viewModel::dismissAddToPlaylist,
            onPickExisting = viewModel::addPendingTracksToPlaylist,
            onCreateNew = viewModel::createPlaylistWithPendingTracks
        )
    }

    if (state.showBatchEditDialog) {
        BatchEditDialog(
            count = state.selectedPaths.size,
            onDismiss = viewModel::dismissBatchEditor,
            onApply = viewModel::applyBatchEdit
        )
    }

    if (showDeleteConfirm) {
        val count = state.duplicateGroups.sumOf { it.deletePaths.size }
        AlertDialog(
            onDismissRequest = { showDeleteConfirm = false },
            title = { Text("Delete $count duplicate files?") },
            text = { Text("One copy from each duplicate group will always be kept. This cannot be undone.") },
            confirmButton = {
                TextButton(
                    onClick = {
                        showDeleteConfirm = false
                        viewModel.deleteSelectedDuplicates()
                    }
                ) { Text("Delete", color = MaterialTheme.colorScheme.error) }
            },
            dismissButton = {
                TextButton(onClick = { showDeleteConfirm = false }) { Text("Cancel") }
            }
        )
    }

    Scaffold(
        containerColor = BgBlack,
        bottomBar = {
            if (state.hasFullAccess) {
                Column(modifier = Modifier.background(BgBlack)) {
                    if (state.selectedTab != TidyTab.PLAYER && state.currentTrack != null) {
                        FloatingMiniPlayer(
                            track = state.currentTrack!!,
                            artwork = state.currentArtwork,
                            isPlaying = state.isPlaying,
                            progress = if (state.durationMs > 0L) {
                                (state.positionMs.toFloat() / state.durationMs.toFloat()).coerceIn(0f, 1f)
                            } else 0f,
                            onTap = { viewModel.onTabSelected(TidyTab.PLAYER) },
                            onTogglePlay = viewModel::togglePlayPause
                        )
                    }
                    NavigationBar(containerColor = Color(0xFF0A0C10)) {
                        NavigationBarItem(
                            selected = state.selectedTab == TidyTab.LIBRARY,
                            onClick = { viewModel.onTabSelected(TidyTab.LIBRARY) },
                            icon = { Icon(Icons.Default.GridView, contentDescription = null) },
                            label = { Text("Library") }
                        )
                        NavigationBarItem(
                            selected = state.selectedTab == TidyTab.PLAYER,
                            onClick = { viewModel.onTabSelected(TidyTab.PLAYER) },
                            icon = { Icon(Icons.Default.Album, contentDescription = null) },
                            label = { Text("Player") }
                        )
                        NavigationBarItem(
                            selected = state.selectedTab == TidyTab.ORGANIZE,
                            onClick = { viewModel.onTabSelected(TidyTab.ORGANIZE) },
                            icon = { Icon(Icons.Default.DriveFileMove, contentDescription = null) },
                            label = { Text("Organize") }
                        )
                        NavigationBarItem(
                            selected = state.selectedTab == TidyTab.DUPLICATES,
                            onClick = { viewModel.onTabSelected(TidyTab.DUPLICATES) },
                            icon = { Icon(Icons.Default.ContentCopy, contentDescription = null) },
                            label = { Text("Dupes") }
                        )
                    }
                }
            }
        }
    ) { innerPadding ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
        ) {
            if (!state.hasFullAccess) {
                PermissionPrompt(
                    onGrantClick = {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                            context.startActivity(
                                Intent(
                                    Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                                    Uri.parse("package:${context.packageName}")
                                )
                            )
                        } else {
                            legacyPermLauncher.launch(
                                arrayOf(
                                    Manifest.permission.READ_EXTERNAL_STORAGE,
                                    Manifest.permission.WRITE_EXTERNAL_STORAGE
                                )
                            )
                        }
                    }
                )
                return@Box
            }

            when (state.selectedTab) {
                TidyTab.LIBRARY -> PowerampLibraryHost(
                    state = state,
                    loadThumbnail = { viewModel.loadThumbnail(it) },
                    onOpenCategory = viewModel::openCategory,
                    onOpenGroup = viewModel::openGroup,
                    onBack = { viewModel.navigateLibraryBack() },
                    onScan = viewModel::scanLibrary,
                    onAutoFetchLyrics = viewModel::autoFetchAllLyrics,
                    onSearchChanged = viewModel::onSearchQueryChanged,
                    onPlayTrack = { viewModel.playTrack(it, openPlayerTab = true) },
                    onEditTrack = viewModel::openEditor,
                    onRenameFolder = viewModel::openFolderRename,
                    onToggleSelect = viewModel::toggleTrackSelection,
                    onSelectAll = viewModel::selectAllTracks,
                    onClearSelection = viewModel::clearSelection,
                    onOpenBatchEdit = viewModel::openBatchEditor,
                    onBatchAutoTag = viewModel::autoUpdateSelectedFromLyrics,
                    onBatchAddToPlaylist = { viewModel.openAddToPlaylist(state.selectedPaths.toList()) },
                    onCreatePlaylist = viewModel::openCreatePlaylistDialog,
                    onDeletePlaylist = viewModel::deletePlaylist,
                    onRemoveFromPlaylist = viewModel::removeTrackFromCurrentPlaylist
                )

                TidyTab.PLAYER -> NowPlayingScreen(
                    state = state,
                    onTogglePlay = viewModel::togglePlayPause,
                    onSeek = viewModel::seekTo,
                    onNext = viewModel::skipNext,
                    onPrev = viewModel::skipPrevious,
                    onToggleShuffle = viewModel::toggleShuffle,
                    onCycleRepeat = viewModel::cycleRepeatMode,
                    onToggleLyrics = viewModel::toggleLyricsView,
                    onRefreshLyrics = { viewModel.loadLyricsForCurrent(forceRefresh = true) },
                    onEditTrack = { state.currentTrack?.let(viewModel::openEditor) },
                    onAutoTagFromLyrics = viewModel::autoUpdateCurrentFromLyrics,
                    onAddCurrentToPlaylist = { state.currentTrack?.let { viewModel.openAddToPlaylist(listOf(it.path)) } }
                )

                TidyTab.ORGANIZE -> OrganizeScreen(
                    state = state,
                    onPatternChanged = viewModel::onPatternChanged,
                    onToggleFolders = viewModel::onOrganizeFoldersToggled,
                    onToggleItem = viewModel::toggleOrganizeItem,
                    onApply = viewModel::applyOrganizeChanges
                )

                TidyTab.DUPLICATES -> DuplicatesScreen(
                    state = state,
                    onToggleSimilar = viewModel::onIncludeSimilarToggled,
                    onToggleDelete = viewModel::toggleDuplicateDelete,
                    onDeleteClick = { showDeleteConfirm = true }
                )
            }
        }
    }
}

@Composable
private fun PowerampLibraryHost(
    state: MainUiState,
    loadThumbnail: suspend (String) -> Bitmap?,
    onOpenCategory: (LibraryCategory) -> Unit,
    onOpenGroup: (TrackGroup) -> Unit,
    onBack: () -> Unit,
    onScan: () -> Unit,
    onAutoFetchLyrics: () -> Unit,
    onSearchChanged: (String) -> Unit,
    onPlayTrack: (TrackItem) -> Unit,
    onEditTrack: (TrackItem) -> Unit,
    onRenameFolder: (TrackGroup) -> Unit,
    onToggleSelect: (String) -> Unit,
    onSelectAll: (List<TrackItem>) -> Unit,
    onClearSelection: () -> Unit,
    onOpenBatchEdit: () -> Unit,
    onBatchAutoTag: () -> Unit,
    onBatchAddToPlaylist: () -> Unit,
    onCreatePlaylist: () -> Unit,
    onDeletePlaylist: (String) -> Unit,
    onRemoveFromPlaylist: (String) -> Unit
) {
    var menuExpanded by remember { mutableStateOf(false) }

    val headerTitle = when {
        state.selectedGroupTitle != null -> state.selectedGroupTitle
        else -> state.libraryCategory.label
    }

    Column(modifier = Modifier.fillMaxSize().background(BgBlack)) {
        // Poweramp-style large header with circular outlined ⋮ button
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 20.dp, vertical = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                if (state.libraryCategory != LibraryCategory.HOME) {
                    IconButton(onClick = onBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back", tint = MaterialTheme.colorScheme.onBackground)
                    }
                }
                Text(
                    text = headerTitle,
                    fontSize = 30.sp,
                    fontWeight = FontWeight.Light,
                    color = MaterialTheme.colorScheme.onBackground,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
            Box {
                Box(
                    modifier = Modifier
                        .size(42.dp)
                        .clip(CircleShape)
                        .border(1.5.dp, Color(0xFF9AA3B2), CircleShape)
                        .clickable { menuExpanded = true },
                    contentAlignment = Alignment.Center
                ) {
                    Icon(Icons.Default.MoreVert, contentDescription = "Menu", tint = MaterialTheme.colorScheme.onBackground)
                }
                DropdownMenu(expanded = menuExpanded, onDismissRequest = { menuExpanded = false }) {
                    DropdownMenuItem(
                        text = { Text("Rescan Music Library") },
                        onClick = { menuExpanded = false; onScan() }
                    )
                    DropdownMenuItem(
                        text = { Text("Auto-Save All Lyrics") },
                        onClick = { menuExpanded = false; onAutoFetchLyrics() }
                    )
                }
            }
        }

        state.statusMessage?.let {
            Text(
                text = it,
                modifier = Modifier.padding(horizontal = 20.dp, vertical = 4.dp),
                style = MaterialTheme.typography.labelMedium,
                color = AccentTeal
            )
        }
        state.errorMessage?.let {
            Text(
                text = it,
                modifier = Modifier.padding(horizontal = 20.dp, vertical = 4.dp),
                style = MaterialTheme.typography.labelMedium,
                color = MaterialTheme.colorScheme.error
            )
        }

        if (state.tracks.isEmpty() && !state.isScanning) {
            Box(modifier = Modifier.fillMaxSize().padding(24.dp), contentAlignment = Alignment.Center) {
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text("Your library is saved once scanned.", color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Button(onClick = onScan) { Text("Scan Music Files") }
                }
            }
            return@Column
        }

        when {
            state.libraryCategory == LibraryCategory.HOME -> {
                LazyColumn(
                    modifier = Modifier.fillMaxSize().padding(horizontal = 16.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    item {
                        CategoryRow("All Songs", state.tracks.size, Icons.Default.MusicNote, BadgeAllSongs) {
                            onOpenCategory(LibraryCategory.ALL_SONGS)
                        }
                    }
                    item {
                        val count = state.tracks.map { it.folderPath }.distinct().size
                        CategoryRow("Folders", count, Icons.Default.Folder, BadgeFolders) {
                            onOpenCategory(LibraryCategory.FOLDERS)
                        }
                    }
                    item {
                        val count = state.tracks.map { it.album }.distinct().size
                        CategoryRow("Albums", count, Icons.Default.Album, BadgeAlbums) {
                            onOpenCategory(LibraryCategory.ALBUMS)
                        }
                    }
                    item {
                        val count = state.tracks.map { it.artist }.distinct().size
                        CategoryRow("Artists", count, Icons.Default.Mic, BadgeArtists) {
                            onOpenCategory(LibraryCategory.ARTISTS)
                        }
                    }
                    item {
                        CategoryRow("Playlists", state.playlists.size, Icons.Default.QueueMusic, BadgePlaylists) {
                            onOpenCategory(LibraryCategory.PLAYLISTS)
                        }
                    }
                    item {
                        val count = state.tracks.count { it.lastPlayedMs > 0L }
                        CategoryRow("Recently Played", count, Icons.Default.History, BadgeRecentPlayed) {
                            onOpenCategory(LibraryCategory.RECENTLY_PLAYED)
                        }
                    }
                    item {
                        CategoryRow("Recently Added", state.tracks.size, Icons.Default.Add, BadgeRecentAdded) {
                            onOpenCategory(LibraryCategory.RECENTLY_ADDED)
                        }
                    }
                }
            }

            state.selectedGroupKey == null &&
                (state.libraryCategory == LibraryCategory.FOLDERS ||
                    state.libraryCategory == LibraryCategory.ALBUMS ||
                    state.libraryCategory == LibraryCategory.ARTISTS) -> {
                val groups = remember(state.tracks, state.libraryCategory) {
                    when (state.libraryCategory) {
                        LibraryCategory.FOLDERS -> state.tracks.groupBy { it.folderPath }.map { (folderPath, list) ->
                            TrackGroup(
                                key = folderPath,
                                title = list.first().folderName,
                                subtitle = "${list.size} songs • $folderPath",
                                representativeTrackPath = list.first().path,
                                tracks = list.sortedBy { it.name.lowercase() },
                                isFolder = true
                            )
                        }.sortedBy { it.title.lowercase() }

                        LibraryCategory.ALBUMS -> state.tracks.groupBy { it.album }.map { (album, list) ->
                            TrackGroup(
                                key = album,
                                title = album,
                                subtitle = "${list.first().artist} • ${list.size} songs",
                                representativeTrackPath = list.first().path,
                                tracks = list.sortedBy { it.trackNumber ?: 999 }
                            )
                        }.sortedBy { it.title.lowercase() }

                        LibraryCategory.ARTISTS -> state.tracks.groupBy { it.artist }.map { (artist, list) ->
                            val albumCount = list.map { it.album }.distinct().size
                            TrackGroup(
                                key = artist,
                                title = artist,
                                subtitle = "$albumCount albums • ${list.size} songs",
                                representativeTrackPath = list.first().path,
                                tracks = list.sortedBy { it.title.lowercase() }
                            )
                        }.sortedBy { it.title.lowercase() }

                        else -> emptyList()
                    }
                }

                LazyColumn(
                    modifier = Modifier.fillMaxSize().padding(horizontal = 16.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    items(groups, key = { it.key }) { group ->
                        GroupArtCard(
                            group = group,
                            loadThumbnail = loadThumbnail,
                            onClick = { onOpenGroup(group) },
                            onRenameFolder = if (group.isFolder) ({ onRenameFolder(group) }) else null
                        )
                    }
                }
            }

            state.selectedGroupKey == null && state.libraryCategory == LibraryCategory.PLAYLISTS -> {
                Column(modifier = Modifier.fillMaxSize().padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Button(onClick = onCreatePlaylist, modifier = Modifier.fillMaxWidth()) {
                        Icon(Icons.Default.Add, contentDescription = null, modifier = Modifier.size(18.dp))
                        Spacer(modifier = Modifier.width(8.dp))
                        Text("New Playlist")
                    }
                    if (state.playlists.isEmpty()) {
                        Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                            Text("No playlists yet. Tap New Playlist to create one.", color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    } else {
                        LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            items(state.playlists, key = { it.id }) { pl ->
                                val repPath = pl.trackPaths.firstOrNull() ?: ""
                                var art by remember(repPath) { mutableStateOf<Bitmap?>(null) }
                                LaunchedEffect(repPath) { if (repPath.isNotBlank()) art = loadThumbnail(repPath) }
                                Card(
                                    modifier = Modifier.fillMaxWidth().clickable {
                                        onOpenGroup(TrackGroup(key = pl.id, title = pl.name, subtitle = "${pl.trackPaths.size} songs", representativeTrackPath = repPath, tracks = emptyList()))
                                    },
                                    colors = CardDefaults.cardColors(containerColor = SurfaceCard)
                                ) {
                                    Row(modifier = Modifier.fillMaxWidth().padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
                                        ArtworkThumb(bitmap = art, sizeDp = 50, isFolder = false)
                                        Spacer(modifier = Modifier.width(12.dp))
                                        Column(modifier = Modifier.weight(1f)) {
                                            Text(pl.name, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                            Text("${pl.trackPaths.size} songs", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                        }
                                        IconButton(onClick = { onDeletePlaylist(pl.id) }) {
                                            Icon(Icons.Default.Delete, contentDescription = "Delete playlist", tint = MaterialTheme.colorScheme.onSurfaceVariant)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            else -> {
                val tracksToShow = remember(state.tracks, state.libraryCategory, state.selectedGroupKey) {
                    when {
                        state.selectedGroupKey != null && state.libraryCategory == LibraryCategory.FOLDERS ->
                            state.tracks.filter { it.folderPath == state.selectedGroupKey }.sortedBy { it.name.lowercase() }
                        state.selectedGroupKey != null && state.libraryCategory == LibraryCategory.ALBUMS ->
                            state.tracks.filter { it.album == state.selectedGroupKey }.sortedBy { it.trackNumber ?: 999 }
                        state.selectedGroupKey != null && state.libraryCategory == LibraryCategory.ARTISTS ->
                            state.tracks.filter { it.artist == state.selectedGroupKey }.sortedBy { it.title.lowercase() }
                        state.selectedGroupKey != null && state.libraryCategory == LibraryCategory.PLAYLISTS -> {
                            val pl = state.playlists.firstOrNull { it.id == state.selectedGroupKey }
                            val byPath = state.tracks.associateBy { it.path }
                            pl?.trackPaths?.mapNotNull { byPath[it] } ?: emptyList()
                        }
                        state.libraryCategory == LibraryCategory.RECENTLY_PLAYED ->
                            state.tracks.filter { it.lastPlayedMs > 0L }.sortedByDescending { it.lastPlayedMs }
                        state.libraryCategory == LibraryCategory.RECENTLY_ADDED ->
                            state.tracks.sortedByDescending { it.dateAddedMs }
                        else -> state.tracks
                    }
                }

                TrackListSection(
                    tracks = tracksToShow,
                    state = state,
                    loadThumbnail = loadThumbnail,
                    onSearchChanged = onSearchChanged,
                    onPlayTrack = onPlayTrack,
                    onEditTrack = onEditTrack,
                    onToggleSelect = onToggleSelect,
                    onSelectAll = onSelectAll,
                    onClearSelection = onClearSelection,
                    onOpenBatchEdit = onOpenBatchEdit,
                    onBatchAutoTag = onBatchAutoTag,
                    onBatchAddToPlaylist = onBatchAddToPlaylist,
                    isPlaylistView = state.libraryCategory == LibraryCategory.PLAYLISTS && state.selectedGroupKey != null,
                    onRemoveFromPlaylist = onRemoveFromPlaylist
                )
            }
        }
    }
}

@Composable
private fun CategoryRow(
    title: String,
    count: Int,
    icon: ImageVector,
    badgeColor: Color,
    onClick: () -> Unit
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable { onClick() }
            .padding(vertical = 10.dp, horizontal = 4.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(
            modifier = Modifier
                .size(44.dp)
                .clip(CircleShape)
                .background(badgeColor.copy(alpha = 0.85f)),
            contentAlignment = Alignment.Center
        ) {
            Icon(icon, contentDescription = null, tint = Color(0xFF0A0C10), modifier = Modifier.size(24.dp))
        }
        Spacer(modifier = Modifier.width(18.dp))
        Text(
            text = title,
            fontSize = 21.sp,
            fontWeight = FontWeight.Normal,
            color = MaterialTheme.colorScheme.onBackground,
            modifier = Modifier.weight(1f)
        )
        Text(
            text = count.toString(),
            style = MaterialTheme.typography.labelMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
    }
}

@Composable
private fun GroupArtCard(
    group: TrackGroup,
    loadThumbnail: suspend (String) -> Bitmap?,
    onClick: () -> Unit,
    onRenameFolder: (() -> Unit)?
) {
    var art by remember(group.representativeTrackPath) { mutableStateOf<Bitmap?>(null) }
    LaunchedEffect(group.representativeTrackPath) {
        art = loadThumbnail(group.representativeTrackPath)
    }

    Card(
        modifier = Modifier.fillMaxWidth().clickable { onClick() },
        colors = CardDefaults.cardColors(containerColor = SurfaceCard)
    ) {
        Row(
            modifier = Modifier.fillMaxWidth().padding(10.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            ArtworkThumb(bitmap = art, sizeDp = 52, isFolder = group.isFolder)
            Spacer(modifier = Modifier.width(12.dp))
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = group.title,
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                Text(
                    text = group.subtitle,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
            if (onRenameFolder != null) {
                IconButton(onClick = onRenameFolder) {
                    Icon(Icons.Default.Edit, contentDescription = "Rename folder", tint = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        }
    }
}

@Composable
private fun TrackListSection(
    tracks: List<TrackItem>,
    state: MainUiState,
    loadThumbnail: suspend (String) -> Bitmap?,
    onSearchChanged: (String) -> Unit,
    onPlayTrack: (TrackItem) -> Unit,
    onEditTrack: (TrackItem) -> Unit,
    onToggleSelect: (String) -> Unit,
    onSelectAll: (List<TrackItem>) -> Unit,
    onClearSelection: () -> Unit,
    onOpenBatchEdit: () -> Unit,
    onBatchAutoTag: () -> Unit,
    onBatchAddToPlaylist: () -> Unit,
    onCreatePlaylist: () -> Unit,
    onDeletePlaylist: (String) -> Unit,
    onRemoveFromPlaylist: (String) -> Unit
) {
    val filtered = remember(tracks, state.searchQuery) {
        val q = state.searchQuery.trim().lowercase()
        if (q.isEmpty()) tracks
        else tracks.filter {
            it.title.lowercase().contains(q) ||
                it.artist.lowercase().contains(q) ||
                it.album.lowercase().contains(q) ||
                it.name.lowercase().contains(q)
        }
    }
    val hasSelection = state.selectedPaths.isNotEmpty()

    Column(
        modifier = Modifier.fillMaxSize().padding(horizontal = 16.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        if (hasSelection) {
            Card(
                modifier = Modifier.fillMaxWidth(),
                colors = CardDefaults.cardColors(containerColor = SurfaceElevated)
            ) {
                Column(modifier = Modifier.padding(10.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text("${state.selectedPaths.size} selected", color = AccentTeal, fontWeight = FontWeight.Bold)
                        Row {
                            IconButton(onClick = { onSelectAll(filtered) }) {
                                Icon(Icons.Default.SelectAll, contentDescription = "Select all")
                            }
                            IconButton(onClick = onClearSelection) {
                                Icon(Icons.Default.Close, contentDescription = "Clear")
                            }
                        }
                    }
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Button(onClick = onOpenBatchEdit, modifier = Modifier.weight(1f), enabled = !state.isBusy) {
                            Icon(Icons.Default.Edit, contentDescription = null, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Batch Edit")
                        }
                        Button(onClick = onBatchAutoTag, modifier = Modifier.weight(1f), enabled = !state.isBusy) {
                            Icon(Icons.Default.AutoAwesome, contentDescription = null, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Auto-Tag")
                        }
                        Button(onClick = onBatchAddToPlaylist, modifier = Modifier.weight(1f), enabled = !state.isBusy) {
                            Icon(Icons.Default.PlaylistAdd, contentDescription = null, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("List")
                        }
                    }
                }
            }
        } else {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(
                    value = state.searchQuery,
                    onValueChange = onSearchChanged,
                    modifier = Modifier.weight(1f),
                    placeholder = { Text("Filter songs...") },
                    leadingIcon = { Icon(Icons.Default.Search, contentDescription = null) },
                    singleLine = true,
                    shape = RoundedCornerShape(14.dp)
                )
                if (filtered.isNotEmpty()) {
                    TextButton(onClick = { onSelectAll(filtered) }) { Text("Select") }
                }
            }
        }

        LazyColumn(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            items(filtered, key = { it.path }) { track ->
                val isCurrent = state.currentTrack?.path == track.path
                val isSelected = track.path in state.selectedPaths
                var art by remember(track.path) { mutableStateOf<Bitmap?>(null) }
                LaunchedEffect(track.path) { art = loadThumbnail(track.path) }

                Card(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable {
                            if (hasSelection) onToggleSelect(track.path) else onPlayTrack(track)
                        },
                    colors = CardDefaults.cardColors(
                        containerColor = if (isSelected || isCurrent) SurfaceElevated else SurfaceCard
                    )
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth().padding(horizontal = 6.dp, vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Checkbox(checked = isSelected, onCheckedChange = { onToggleSelect(track.path) })
                        ArtworkThumb(bitmap = art, sizeDp = 42, isFolder = false)
                        Spacer(modifier = Modifier.width(10.dp))
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = track.title,
                                style = MaterialTheme.typography.titleSmall,
                                fontWeight = FontWeight.SemiBold,
                                color = if (isCurrent) AccentTeal else MaterialTheme.colorScheme.onSurface,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                            Text(
                                text = "${track.artist} • ${track.album}",
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                        if (isPlaylistView) {
                            IconButton(onClick = { onRemoveFromPlaylist(track.path) }) {
                                Icon(Icons.Default.Close, contentDescription = "Remove from playlist", tint = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                        }
                        IconButton(onClick = { onEditTrack(track) }) {
                            Icon(Icons.Default.Edit, contentDescription = "Edit track", tint = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun ArtworkThumb(bitmap: Bitmap?, sizeDp: Int, isFolder: Boolean) {
    Surface(
        color = SurfaceElevated,
        shape = RoundedCornerShape(10.dp),
        modifier = Modifier.size(sizeDp.dp)
    ) {
        if (bitmap != null) {
            Image(
                bitmap = bitmap.asImageBitmap(),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize()
            )
        } else {
            Box(contentAlignment = Alignment.Center) {
                Icon(
                    imageVector = if (isFolder) Icons.Default.Folder else Icons.Default.MusicNote,
                    contentDescription = null,
                    tint = AccentTeal.copy(alpha = 0.7f),
                    modifier = Modifier.size((sizeDp / 2).dp)
                )
            }
        }
    }
}

@Composable
private fun FloatingMiniPlayer(
    track: TrackItem,
    artwork: Bitmap?,
    isPlaying: Boolean,
    progress: Float,
    onTap: () -> Unit,
    onTogglePlay: () -> Unit
) {
    Surface(
        color = SurfaceMini,
        shape = RoundedCornerShape(18.dp),
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 12.dp, vertical = 6.dp)
            .clickable { onTap() }
    ) {
        Column(modifier = Modifier.padding(horizontal = 12.dp, vertical = 10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                ArtworkThumb(bitmap = artwork, sizeDp = 42, isFolder = false)
                Spacer(modifier = Modifier.width(12.dp))
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = "\"${track.title}\" by ${track.artist}",
                        style = MaterialTheme.typography.bodyMedium,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                    Text(
                        text = track.album,
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
                IconButton(onClick = onTogglePlay) {
                    Icon(
                        imageVector = if (isPlaying) Icons.Default.Pause else Icons.Default.PlayArrow,
                        contentDescription = "Play or pause",
                        modifier = Modifier.size(30.dp)
                    )
                }
            }
            Spacer(modifier = Modifier.height(6.dp))
            LinearProgressIndicator(
                progress = { progress },
                modifier = Modifier.fillMaxWidth().height(4.dp).clip(CircleShape),
                color = Color(0xFF9AA3B2),
                trackColor = Color(0xFF2B2F3C)
            )
        }
    }
}

@Composable
private fun NowPlayingScreen(
    state: MainUiState,
    onTogglePlay: () -> Unit,
    onSeek: (Long) -> Unit,
    onNext: () -> Unit,
    onPrev: () -> Unit,
    onToggleShuffle: () -> Unit,
    onCycleRepeat: () -> Unit,
    onToggleLyrics: () -> Unit,
    onRefreshLyrics: () -> Unit,
    onEditTrack: () -> Unit,
    onAutoTagFromLyrics: () -> Unit,
    onAddCurrentToPlaylist: () -> Unit
) {
    val track = state.currentTrack
    val bgBrush = Brush.verticalGradient(colors = listOf(Color(0xFF151C24), BgBlack, BgBlack))

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(bgBrush)
            .padding(horizontal = 22.dp, vertical = 12.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = if (state.showLyricsView) "LYRICS" else "NOW PLAYING",
                style = MaterialTheme.typography.labelLarge,
                letterSpacing = 1.5.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
            Row {
                if (track != null) {
                    IconButton(onClick = onAddCurrentToPlaylist) {
                        Icon(Icons.Default.PlaylistAdd, contentDescription = "Add to playlist", tint = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    IconButton(onClick = onEditTrack) {
                        Icon(Icons.Default.Edit, contentDescription = "Edit track", tint = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    if (state.showLyricsView) {
                        if (state.currentLyrics?.hasMatchedTags == true) {
                            IconButton(onClick = onAutoTagFromLyrics) {
                                Icon(Icons.Default.AutoAwesome, contentDescription = "Auto-tag from lyrics", tint = AccentAmber)
                            }
                        }
                        IconButton(onClick = onRefreshLyrics) {
                            Icon(Icons.Default.Refresh, contentDescription = "Refresh lyrics", tint = AccentTeal)
                        }
                    }
                    IconButton(onClick = onToggleLyrics) {
                        Icon(
                            Icons.Default.Lyrics,
                            contentDescription = "Toggle lyrics",
                            tint = if (state.showLyricsView) AccentTeal else MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                }
            }
        }

        if (track == null) {
            Box(modifier = Modifier.weight(1f), contentAlignment = Alignment.Center) {
                Text("Open Library and tap a song to play.", color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            return
        }

        Spacer(modifier = Modifier.height(10.dp))

        Box(modifier = Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
            if (state.showLyricsView) {
                LyricsPanel(state = state, onSeek = onSeek)
            } else {
                Surface(
                    modifier = Modifier
                        .fillMaxWidth(0.92f)
                        .aspectRatio(1f)
                        .clip(RoundedCornerShape(22.dp))
                        .clickable { onToggleLyrics() },
                    color = SurfaceElevated
                ) {
                    if (state.currentArtwork != null) {
                        Image(
                            bitmap = state.currentArtwork.asImageBitmap(),
                            contentDescription = "Album art",
                            contentScale = ContentScale.Crop,
                            modifier = Modifier.fillMaxSize()
                        )
                    } else {
                        Box(contentAlignment = Alignment.Center) {
                            Icon(Icons.Default.MusicNote, contentDescription = null, modifier = Modifier.size(96.dp), tint = AccentTeal.copy(alpha = 0.6f))
                        }
                    }
                }
            }
        }

        Spacer(modifier = Modifier.height(16.dp))

        Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Column(modifier = Modifier.weight(1f)) {
                Text(track.title, style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text("${track.artist} • ${track.album}", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            Spacer(modifier = Modifier.width(8.dp))
            Surface(color = SurfaceElevated, shape = RoundedCornerShape(8.dp)) {
                Text(track.formatBadge, modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp), style = MaterialTheme.typography.labelSmall, color = AccentAmber, fontWeight = FontWeight.Bold)
            }
        }

        Spacer(modifier = Modifier.height(12.dp))
        val maxDur = state.durationMs.coerceAtLeast(1L).toFloat()
        Slider(
            value = state.positionMs.coerceIn(0L, maxDur.toLong()).toFloat(),
            onValueChange = { onSeek(it.toLong()) },
            valueRange = 0f..maxDur,
            colors = SliderDefaults.colors(thumbColor = AccentTeal, activeTrackColor = AccentTeal, inactiveTrackColor = SurfaceElevated)
        )
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text(formatTime(state.positionMs), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Text(formatTime(state.durationMs), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }

        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceEvenly, verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = onToggleShuffle) {
                Icon(Icons.Default.Shuffle, contentDescription = "Shuffle", tint = if (state.shuffleEnabled) AccentTeal else MaterialTheme.colorScheme.onSurfaceVariant)
            }
            IconButton(onClick = onPrev, modifier = Modifier.size(52.dp)) {
                Icon(Icons.Default.SkipPrevious, contentDescription = "Previous", modifier = Modifier.size(36.dp))
            }
            Surface(modifier = Modifier.size(72.dp).clip(CircleShape).clickable { onTogglePlay() }, color = AccentTeal, shape = CircleShape) {
                Box(contentAlignment = Alignment.Center) {
                    Icon(if (state.isPlaying) Icons.Default.Pause else Icons.Default.PlayArrow, contentDescription = "Play/Pause", tint = Color(0xFF04221E), modifier = Modifier.size(40.dp))
                }
            }
            IconButton(onClick = onNext, modifier = Modifier.size(52.dp)) {
                Icon(Icons.Default.SkipNext, contentDescription = "Next", modifier = Modifier.size(36.dp))
            }
            IconButton(onClick = onCycleRepeat) {
                Icon(
                    if (state.repeatMode == Player.REPEAT_MODE_ONE) Icons.Default.RepeatOne else Icons.Default.Repeat,
                    contentDescription = "Repeat",
                    tint = if (state.repeatMode != Player.REPEAT_MODE_OFF) AccentTeal else MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }
    }
}

@Composable
private fun LyricsPanel(state: MainUiState, onSeek: (Long) -> Unit) {
    val lyrics = state.currentLyrics
    if (state.isLoadingLyrics) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
            CircularProgressIndicator(color = AccentTeal)
            Text("Loading & autosaving lyrics...", color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        return
    }
    if (lyrics == null || !lyrics.hasAny) {
        Text(state.lyricsStatus ?: "No lyrics found.", color = MaterialTheme.colorScheme.onSurfaceVariant)
        return
    }
    if (lyrics.hasSynced) {
        val listState = rememberLazyListState()
        val activeIndex = remember(state.positionMs, lyrics.syncedLines) {
            lyrics.syncedLines.indexOfLast { it.timeMs <= state.positionMs }.coerceAtLeast(0)
        }
        LaunchedEffect(activeIndex) {
            listState.animateScrollToItem((activeIndex - 3).coerceAtLeast(0))
        }
        LazyColumn(
            state = listState,
            modifier = Modifier.fillMaxSize(),
            verticalArrangement = Arrangement.spacedBy(14.dp),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            item { Text("Auto-saved • ${lyrics.source}", style = MaterialTheme.typography.labelSmall, color = AccentAmber) }
            itemsIndexed(lyrics.syncedLines) { index, line ->
                val isActive = index == activeIndex
                Text(
                    text = line.text,
                    modifier = Modifier.fillMaxWidth().clickable { onSeek(line.timeMs) }.padding(horizontal = 8.dp, vertical = 2.dp),
                    textAlign = TextAlign.Center,
                    style = if (isActive) MaterialTheme.typography.titleLarge else MaterialTheme.typography.bodyLarge,
                    fontWeight = if (isActive) FontWeight.Bold else FontWeight.Normal,
                    color = if (isActive) AccentTeal else MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.65f)
                )
            }
        }
    } else {
        LazyColumn(modifier = Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            item { Text("Auto-saved plain lyrics • ${lyrics.source}", style = MaterialTheme.typography.labelSmall, color = AccentAmber) }
            item { Text(lyrics.plainText.orEmpty(), style = MaterialTheme.typography.bodyLarge, lineHeight = 26.sp) }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun OrganizeScreen(
    state: MainUiState,
    onPatternChanged: (RenamePattern) -> Unit,
    onToggleFolders: (Boolean) -> Unit,
    onToggleItem: (String) -> Unit,
    onApply: () -> Unit
) {
    val selectedCount = state.organizePlan.count { it.selected }
    Column(modifier = Modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("Organize", fontSize = 28.sp, fontWeight = FontWeight.Light)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            RenamePattern.entries.forEach { pattern ->
                FilterChip(selected = state.renamePattern == pattern, onClick = { onPatternChanged(pattern) }, label = { Text(pattern.label) })
            }
        }
        Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
            Text("Sort into Music/Artist/Album folders", style = MaterialTheme.typography.bodyMedium)
            Switch(checked = state.organizeIntoFolders, onCheckedChange = onToggleFolders)
        }
        Button(onClick = onApply, modifier = Modifier.fillMaxWidth(), enabled = selectedCount > 0 && !state.isBusy) {
            Icon(Icons.Default.DriveFileMove, contentDescription = null, modifier = Modifier.size(18.dp))
            Spacer(modifier = Modifier.width(8.dp))
            Text("Apply ($selectedCount files)")
        }
        LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(state.organizePlan, key = { it.track.path }) { change ->
                Card(modifier = Modifier.fillMaxWidth(), colors = CardDefaults.cardColors(containerColor = SurfaceCard)) {
                    Row(modifier = Modifier.padding(8.dp), verticalAlignment = Alignment.CenterVertically) {
                        Checkbox(checked = change.selected, onCheckedChange = { onToggleItem(change.track.path) })
                        Column(modifier = Modifier.weight(1f)) {
                            Text(change.track.name, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text("→ ${change.targetName}", style = MaterialTheme.typography.titleSmall, color = AccentTeal, maxLines = 2, overflow = TextOverflow.Ellipsis)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun DuplicatesScreen(
    state: MainUiState,
    onToggleSimilar: (Boolean) -> Unit,
    onToggleDelete: (String, String) -> Unit,
    onDeleteClick: () -> Unit
) {
    val deleteCount = state.duplicateGroups.sumOf { it.deletePaths.size }
    Column(modifier = Modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("Duplicates", fontSize = 28.sp, fontWeight = FontWeight.Light)
        Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
            Text("Also match same Artist + Title", style = MaterialTheme.typography.bodyMedium)
            Switch(checked = state.includeSimilarDuplicates, onCheckedChange = onToggleSimilar)
        }
        Button(onClick = onDeleteClick, modifier = Modifier.fillMaxWidth(), enabled = deleteCount > 0 && !state.isBusy) {
            Icon(Icons.Default.Delete, contentDescription = null, modifier = Modifier.size(18.dp))
            Spacer(modifier = Modifier.width(8.dp))
            Text("Delete Selected ($deleteCount)")
        }
        LazyColumn(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            items(state.duplicateGroups, key = { it.id }) { group ->
                Card(modifier = Modifier.fillMaxWidth(), colors = CardDefaults.cardColors(containerColor = SurfaceCard)) {
                    Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(group.reason, style = MaterialTheme.typography.labelMedium, color = AccentAmber)
                        group.tracks.forEach { track ->
                            val isKeep = track.path == group.keepPath
                            Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                                Checkbox(checked = !isKeep && track.path in group.deletePaths, onCheckedChange = { onToggleDelete(group.id, track.path) }, enabled = !isKeep)
                                Column(modifier = Modifier.weight(1f)) {
                                    Text((if (isKeep) "[KEEP] " else "") + track.name, style = MaterialTheme.typography.bodySmall, color = if (isKeep) AccentTeal else MaterialTheme.colorScheme.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    Text("${formatSize(track.sizeBytes)} • ${track.path}", style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun EditTrackDialog(
    track: TrackItem,
    onDismiss: () -> Unit,
    onSave: (String, String, String, String, String, String) -> Unit
) {
    var fileName by remember(track.path) { mutableStateOf(track.file.nameWithoutExtension) }
    var folderName by remember(track.path) { mutableStateOf(track.folderName) }
    var title by remember(track.path) { mutableStateOf(track.title) }
    var artist by remember(track.path) { mutableStateOf(track.artist) }
    var album by remember(track.path) { mutableStateOf(track.album) }
    var trackNum by remember(track.path) { mutableStateOf(track.trackNumber?.toString() ?: "") }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Edit Track") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                OutlinedTextField(value = title, onValueChange = { title = it }, label = { Text("Song Title") }, singleLine = true)
                OutlinedTextField(value = artist, onValueChange = { artist = it }, label = { Text("Artist") }, singleLine = true)
                OutlinedTextField(value = album, onValueChange = { album = it }, label = { Text("Album") }, singleLine = true)
                OutlinedTextField(value = folderName, onValueChange = { folderName = it }, label = { Text("Folder Name") }, singleLine = true)
                OutlinedTextField(value = fileName, onValueChange = { fileName = it }, label = { Text("File Name (.${track.extension})") }, singleLine = true)
                OutlinedTextField(value = trackNum, onValueChange = { trackNum = it }, label = { Text("Track # (optional)") }, singleLine = true)
            }
        },
        confirmButton = {
            TextButton(onClick = { onSave(fileName, folderName, title, artist, album, trackNum) }) {
                Text("Save", color = AccentTeal)
            }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } }
    )
}

@Composable
private fun RenameFolderDialog(
    currentName: String,
    onDismiss: () -> Unit,
    onSave: (String) -> Unit
) {
    var name by remember(currentName) { mutableStateOf(currentName) }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Rename Folder") },
        text = {
            OutlinedTextField(value = name, onValueChange = { name = it }, label = { Text("Folder Name") }, singleLine = true)
        },
        confirmButton = {
            TextButton(onClick = { onSave(name) }) { Text("Rename", color = AccentTeal) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } }
    )
}

@Composable
private fun BatchEditDialog(
    count: Int,
    onDismiss: () -> Unit,
    onApply: (String, String, String, String, String) -> Unit
) {
    var title by remember { mutableStateOf("") }
    var artist by remember { mutableStateOf("") }
    var album by remember { mutableStateOf("") }
    var folderName by remember { mutableStateOf("") }
    var removeWords by remember { mutableStateOf("") }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Batch Edit ($count tracks)") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("Leave any field blank to keep existing values.", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                OutlinedTextField(value = title, onValueChange = { title = it }, label = { Text("Set Title (optional)") }, singleLine = true)
                OutlinedTextField(value = artist, onValueChange = { artist = it }, label = { Text("Set Artist (optional)") }, singleLine = true)
                OutlinedTextField(value = album, onValueChange = { album = it }, label = { Text("Set Album (optional)") }, singleLine = true)
                OutlinedTextField(value = folderName, onValueChange = { folderName = it }, label = { Text("Move to Folder Name (optional)") }, singleLine = true)
                OutlinedTextField(
                    value = removeWords,
                    onValueChange = { removeWords = it },
                    label = { Text("Remove words (comma-separated)") },
                    placeholder = { Text("Official Video, (HQ), Lyrics") },
                    singleLine = true
                )
            }
        },
        confirmButton = {
            TextButton(onClick = { onApply(title, artist, album, folderName, removeWords) }) {
                Text("Apply", color = AccentTeal)
            }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } }
    )
}

@Composable
private fun CreatePlaylistDialog(
    onDismiss: () -> Unit,
    onCreate: (String) -> Unit
) {
    var name by remember { mutableStateOf("") }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("New Playlist") },
        text = {
            OutlinedTextField(value = name, onValueChange = { name = it }, label = { Text("Playlist Name") }, singleLine = true)
        },
        confirmButton = {
            TextButton(onClick = { onCreate(name) }) { Text("Create", color = AccentTeal) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } }
    )
}

@Composable
private fun AddToPlaylistDialog(
    playlists: List<Playlist>,
    trackCount: Int,
    onDismiss: () -> Unit,
    onPickExisting: (String) -> Unit,
    onCreateNew: (String) -> Unit
) {
    var newName by remember { mutableStateOf("") }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Add $trackCount track(s) to Playlist") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                playlists.forEach { pl ->
                    Card(
                        modifier = Modifier.fillMaxWidth().clickable { onPickExisting(pl.id) },
                        colors = CardDefaults.cardColors(containerColor = SurfaceElevated)
                    ) {
                        Text(
                            text = "${pl.name} (${pl.trackPaths.size})",
                            modifier = Modifier.padding(12.dp),
                            style = MaterialTheme.typography.bodyMedium
                        )
                    }
                }
                OutlinedTextField(
                    value = newName,
                    onValueChange = { newName = it },
                    label = { Text("Or create new playlist") },
                    singleLine = true
                )
            }
        },
        confirmButton = {
            TextButton(
                onClick = { if (newName.isNotBlank()) onCreateNew(newName) else onDismiss() }
            ) { Text(if (newName.isNotBlank()) "Create & Add" else "Done", color = AccentTeal) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } }
    )
}

@Composable
private fun PermissionPrompt(onGrantClick: () -> Unit) {
    Column(
        modifier = Modifier.fillMaxSize().padding(24.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp, Alignment.CenterVertically),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Icon(Icons.Default.MusicNote, contentDescription = null, modifier = Modifier.size(64.dp), tint = AccentTeal)
        Text("File Access Needed", style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
        Text(
            "Grant file access so MusicTidy can organize, rename, play, and clean up your music library.",
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.Center
        )
        Button(onClick = onGrantClick) { Text("Grant File Access") }
    }
}

private fun formatSize(bytes: Long): String {
    val mb = bytes / (1024.0 * 1024.0)
    return if (mb >= 1.0) String.format("%.1f MB", mb) else "${bytes / 1024} KB"
}

private fun formatTime(ms: Long): String {
    val totalSec = (ms / 1000L).coerceAtLeast(0L)
    return String.format("%d:%02d", totalSec / 60L, totalSec % 60L)
}
MUSICTIDY_V4_EOF

cat << 'MUSICTIDY_V4_EOF' > "app/src/main/java/com/example/musictidy/ui/MainViewModel.kt"
package com.example.musictidy.ui

import android.Manifest
import android.app.Application
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.os.Environment
import androidx.core.content.ContextCompat
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import com.example.musictidy.data.DuplicateGroup
import com.example.musictidy.data.LibraryCategory
import com.example.musictidy.data.LyricsPayload
import com.example.musictidy.data.LyricsRepository
import com.example.musictidy.data.MusicRepository
import com.example.musictidy.data.OrganizeChange
import com.example.musictidy.data.Playlist
import com.example.musictidy.data.PlaylistStore
import com.example.musictidy.data.RenamePattern
import com.example.musictidy.data.TrackGroup
import com.example.musictidy.data.TrackItem
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

enum class TidyTab {
    LIBRARY,
    PLAYER,
    ORGANIZE,
    DUPLICATES
}

data class MainUiState(
    val hasFullAccess: Boolean = false,
    val selectedTab: TidyTab = TidyTab.LIBRARY,
    val libraryCategory: LibraryCategory = LibraryCategory.HOME,
    val selectedGroupKey: String? = null,
    val selectedGroupTitle: String? = null,
    val isScanning: Boolean = false,
    val scannedCount: Int = 0,
    val tracks: List<TrackItem> = emptyList(),
    val playlists: List<Playlist> = emptyList(),
    val showAddToPlaylistDialog: Boolean = false,
    val pendingPlaylistPaths: List<String> = emptyList(),
    val showCreatePlaylistDialog: Boolean = false,
    val searchQuery: String = "",
    // Playback
    val currentTrack: TrackItem? = null,
    val currentArtwork: Bitmap? = null,
    val isPlaying: Boolean = false,
    val positionMs: Long = 0L,
    val durationMs: Long = 0L,
    val shuffleEnabled: Boolean = false,
    val repeatMode: Int = Player.REPEAT_MODE_OFF,
    // Lyrics (autosaved automatically!)
    val showLyricsView: Boolean = false,
    val isLoadingLyrics: Boolean = false,
    val currentLyrics: LyricsPayload? = null,
    val lyricsStatus: String? = null,
    // Editors
    val editingTrack: TrackItem? = null,
    val renamingFolder: TrackGroup? = null,
    val selectedPaths: Set<String> = emptySet(),
    val showBatchEditDialog: Boolean = false,
    // Organize & Dupes
    val renamePattern: RenamePattern = RenamePattern.ARTIST_TITLE,
    val organizeIntoFolders: Boolean = true,
    val organizePlan: List<OrganizeChange> = emptyList(),
    val includeSimilarDuplicates: Boolean = true,
    val duplicateGroups: List<DuplicateGroup> = emptyList(),
    val isBusy: Boolean = false,
    val statusMessage: String? = null,
    val errorMessage: String? = null
)

class MainViewModel(application: Application) : AndroidViewModel(application) {

    private val repository = MusicRepository(application.applicationContext)
    private val playlistStore = PlaylistStore(application.applicationContext)
    private val lyricsRepository = LyricsRepository(application.applicationContext)
    private val player = ExoPlayer.Builder(application.applicationContext)
        .setAudioAttributes(
            AudioAttributes.Builder()
                .setContentType(C.AUDIO_CONTENT_TYPE_MUSIC)
                .setUsage(C.USAGE_MEDIA)
                .build(),
            true
        )
        .setHandleAudioBecomingNoisy(true)
        .setWakeMode(C.WAKE_MODE_LOCAL)
        .build()

    private val _uiState = MutableStateFlow(MainUiState())
    val uiState: StateFlow<MainUiState> = _uiState.asStateFlow()

    init {
        refreshPermissionState()

        // Load persisted library instantly — no rescan needed every launch!
        val cachedPlaylists = playlistStore.loadAll()
        _uiState.update { it.copy(playlists = cachedPlaylists) }
        val cached = repository.loadCachedLibrary()
        if (cached.isNotEmpty()) {
            _uiState.update {
                it.copy(
                    tracks = cached,
                    organizePlan = repository.buildOrganizePlan(
                        cached,
                        it.renamePattern,
                        it.organizeIntoFolders
                    )
                )
            }
        }

        player.addListener(object : Player.Listener {
            override fun onIsPlayingChanged(isPlaying: Boolean) {
                _uiState.update { it.copy(isPlaying = isPlaying) }
            }

            override fun onPlaybackStateChanged(playbackState: Int) {
                val dur = player.duration.takeIf { it > 0L } ?: _uiState.value.currentTrack?.durationMs ?: 0L
                _uiState.update { it.copy(durationMs = dur) }
                if (playbackState == Player.STATE_ENDED) {
                    skipNext()
                }
            }
        })

        viewModelScope.launch {
            while (true) {
                if (player.isPlaying) {
                    val pos = player.currentPosition.coerceAtLeast(0L)
                    val dur = player.duration.takeIf { it > 0L } ?: _uiState.value.durationMs
                    _uiState.update { it.copy(positionMs = pos, durationMs = dur) }
                }
                delay(200L)
            }
        }
    }

    override fun onCleared() {
        super.onCleared()
        player.release()
    }

    suspend fun loadThumbnail(path: String): Bitmap? = repository.loadAlbumArt(path, maxSizePx = 180)

    fun refreshPermissionState() {
        val ctx = getApplication<Application>()
        val granted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Environment.isExternalStorageManager()
        } else {
            ContextCompat.checkSelfPermission(
                ctx,
                Manifest.permission.WRITE_EXTERNAL_STORAGE
            ) == PackageManager.PERMISSION_GRANTED
        }
        _uiState.update { it.copy(hasFullAccess = granted) }
    }

    fun onTabSelected(tab: TidyTab) {
        _uiState.update { it.copy(selectedTab = tab) }
    }

    fun openCategory(category: LibraryCategory) {
        _uiState.update {
            it.copy(
                selectedTab = TidyTab.LIBRARY,
                libraryCategory = category,
                selectedGroupKey = null,
                selectedGroupTitle = null,
                selectedPaths = emptySet()
            )
        }
    }

    fun openGroup(group: TrackGroup) {
        _uiState.update {
            it.copy(
                selectedGroupKey = group.key,
                selectedGroupTitle = group.title,
                selectedPaths = emptySet()
            )
        }
    }

    fun navigateLibraryBack(): Boolean {
        val state = _uiState.value
        return when {
            state.selectedPaths.isNotEmpty() -> {
                clearSelection(); true
            }
            state.selectedGroupKey != null -> {
                _uiState.update { it.copy(selectedGroupKey = null, selectedGroupTitle = null) }; true
            }
            state.libraryCategory != LibraryCategory.HOME -> {
                _uiState.update { it.copy(libraryCategory = LibraryCategory.HOME) }; true
            }
            else -> false
        }
    }

    fun onSearchQueryChanged(query: String) {
        _uiState.update { it.copy(searchQuery = query) }
    }

    fun toggleLyricsView() {
        _uiState.update { it.copy(showLyricsView = !it.showLyricsView) }
    }

    fun playTrack(track: TrackItem, openPlayerTab: Boolean = true) {
        val mediaItem = MediaItem.fromUri(Uri.fromFile(track.file))
        player.setMediaItem(mediaItem)
        player.prepare()
        player.play()

        val now = System.currentTimeMillis()
        val updatedTracks = _uiState.value.tracks.map {
            if (it.path == track.path) it.copy(lastPlayedMs = now, playCount = it.playCount + 1) else it
        }
        val updatedCurrent = updatedTracks.firstOrNull { it.path == track.path } ?: track
        repository.saveCachedLibrary(updatedTracks)

        _uiState.update {
            it.copy(
                tracks = updatedTracks,
                currentTrack = updatedCurrent,
                currentArtwork = null,
                isPlaying = true,
                positionMs = 0L,
                durationMs = track.durationMs,
                currentLyrics = null,
                lyricsStatus = null,
                selectedTab = if (openPlayerTab) TidyTab.PLAYER else it.selectedTab
            )
        }

        viewModelScope.launch {
            val art = repository.loadAlbumArt(track.path, maxSizePx = 600)
            if (_uiState.value.currentTrack?.path == track.path) {
                _uiState.update { it.copy(currentArtwork = art) }
            }
        }

        // Automatically fetch & save .lrc lyrics with zero button tap!
        loadLyricsForCurrent(forceRefresh = false)
    }

    fun togglePlayPause() {
        val current = _uiState.value.currentTrack
        if (current == null) {
            _uiState.value.tracks.firstOrNull()?.let { playTrack(it, openPlayerTab = false) }
            return
        }
        if (player.isPlaying) player.pause() else player.play()
    }

    fun seekTo(ms: Long) {
        val clamped = ms.coerceIn(0L, _uiState.value.durationMs.coerceAtLeast(1L))
        player.seekTo(clamped)
        _uiState.update { it.copy(positionMs = clamped) }
    }

    fun skipNext() {
        val list = _uiState.value.tracks
        if (list.isEmpty()) return
        val current = _uiState.value.currentTrack
        if (_uiState.value.repeatMode == Player.REPEAT_MODE_ONE && current != null) {
            playTrack(current, openPlayerTab = false); return
        }
        val next = if (_uiState.value.shuffleEnabled && list.size > 1) {
            list.filter { it.path != current?.path }.random()
        } else {
            val idx = list.indexOfFirst { it.path == current?.path }
            if (idx == -1 || idx == list.lastIndex) list.first() else list[idx + 1]
        }
        playTrack(next, openPlayerTab = false)
    }

    fun skipPrevious() {
        if (player.currentPosition > 3000L) {
            seekTo(0L); return
        }
        val list = _uiState.value.tracks
        if (list.isEmpty()) return
        val current = _uiState.value.currentTrack
        val idx = list.indexOfFirst { it.path == current?.path }
        val prev = if (idx <= 0) list.last() else list[idx - 1]
        playTrack(prev, openPlayerTab = false)
    }

    fun toggleShuffle() {
        _uiState.update { it.copy(shuffleEnabled = !it.shuffleEnabled) }
    }

    fun cycleRepeatMode() {
        val next = when (_uiState.value.repeatMode) {
            Player.REPEAT_MODE_OFF -> Player.REPEAT_MODE_ALL
            Player.REPEAT_MODE_ALL -> Player.REPEAT_MODE_ONE
            else -> Player.REPEAT_MODE_OFF
        }
        _uiState.update { it.copy(repeatMode = next) }
    }

    fun loadLyricsForCurrent(forceRefresh: Boolean) {
        val track = _uiState.value.currentTrack ?: return
        viewModelScope.launch {
            _uiState.update { it.copy(isLoadingLyrics = true, lyricsStatus = null) }
            val result = lyricsRepository.getLyrics(track, forceRefresh)
            if (_uiState.value.currentTrack?.path == track.path) {
                _uiState.update {
                    it.copy(
                        isLoadingLyrics = false,
                        currentLyrics = result,
                        lyricsStatus = if (result == null) "No lyrics found on LRCLIB." else null
                    )
                }
            }
        }
    }

    fun autoFetchAllLyrics() {
        val list = _uiState.value.tracks
        if (list.isEmpty() || _uiState.value.isBusy) return
        viewModelScope.launch {
            _uiState.update { it.copy(isBusy = true, statusMessage = "Auto-saving lyrics (0/${list.size})...") }
            var saved = 0
            list.forEachIndexed { idx, track ->
                val payload = lyricsRepository.getLyrics(track, forceRefresh = false)
                if (payload != null && payload.hasAny) saved++
                if (idx % 3 == 0 || idx == list.lastIndex) {
                    _uiState.update { it.copy(statusMessage = "Auto-saving lyrics (${idx + 1}/${list.size}, found $saved)...") }
                }
            }
            _uiState.update {
                it.copy(isBusy = false, statusMessage = "Lyrics auto-saved for $saved / ${list.size} tracks.")
            }
        }
    }

    fun openEditor(track: TrackItem) {
        _uiState.update { it.copy(editingTrack = track, errorMessage = null) }
    }

    fun dismissEditor() {
        _uiState.update { it.copy(editingTrack = null) }
    }

    fun openFolderRename(group: TrackGroup) {
        _uiState.update { it.copy(renamingFolder = group, errorMessage = null) }
    }

    fun dismissFolderRename() {
        _uiState.update { it.copy(renamingFolder = null) }
    }

    fun saveFolderRename(group: TrackGroup, newFolderName: String) {
        viewModelScope.launch {
            _uiState.update { it.copy(isBusy = true, renamingFolder = null) }
            repository.renameFolder(group.key, newFolderName, _uiState.value.tracks)
                .onSuccess { updatedTracks ->
                    _uiState.update { state ->
                        state.copy(
                            isBusy = false,
                            tracks = updatedTracks,
                            organizePlan = repository.buildOrganizePlan(updatedTracks, state.renamePattern, state.organizeIntoFolders),
                            statusMessage = "Renamed folder to '$newFolderName'."
                        )
                    }
                }
                .onFailure { err ->
                    _uiState.update { it.copy(isBusy = false, errorMessage = err.message ?: "Folder rename failed.") }
                }
        }
    }

    fun saveTrackEdits(
        track: TrackItem,
        newBaseFileName: String,
        newFolderName: String,
        newTitle: String,
        newArtist: String,
        newAlbum: String,
        trackNumberRaw: String
    ) {
        val parsedTrackNum = trackNumberRaw.trim().toIntOrNull()
        viewModelScope.launch {
            _uiState.update { it.copy(isBusy = true, errorMessage = null) }
            repository.editTrack(
                track = track,
                newBaseFileName = newBaseFileName,
                newFolderName = newFolderName,
                newTitle = newTitle,
                newArtist = newArtist,
                newAlbum = newAlbum,
                newTrackNumber = parsedTrackNum
            ).onSuccess { updated ->
                val newTracks = _uiState.value.tracks.map { if (it.path == track.path) updated else it }
                repository.saveCachedLibrary(newTracks)
                _uiState.update { state ->
                    state.copy(
                        isBusy = false,
                        editingTrack = null,
                        tracks = newTracks,
                        currentTrack = if (state.currentTrack?.path == track.path) updated else state.currentTrack,
                        organizePlan = repository.buildOrganizePlan(newTracks, state.renamePattern, state.organizeIntoFolders),
                        statusMessage = "Saved '${updated.title}'."
                    )
                }
                if (_uiState.value.currentTrack?.path == updated.path) {
                    loadLyricsForCurrent(forceRefresh = false)
                }
            }.onFailure { err ->
                _uiState.update { it.copy(isBusy = false, errorMessage = err.message ?: "Failed to save edits.") }
            }
        }
    }

    fun toggleTrackSelection(path: String) {
        _uiState.update { state ->
            val next = state.selectedPaths.toMutableSet()
            if (!next.add(path)) next.remove(path)
            state.copy(selectedPaths = next)
        }
    }

    fun selectAllTracks(visibleTracks: List<TrackItem>) {
        _uiState.update { it.copy(selectedPaths = visibleTracks.map { t -> t.path }.toSet()) }
    }

    fun clearSelection() {
        _uiState.update { it.copy(selectedPaths = emptySet(), showBatchEditDialog = false) }
    }

    fun openBatchEditor() {
        if (_uiState.value.selectedPaths.isNotEmpty()) {
            _uiState.update { it.copy(showBatchEditDialog = true) }
        }
    }

    fun dismissBatchEditor() {
        _uiState.update { it.copy(showBatchEditDialog = false) }
    }

    fun applyBatchEdit(
        newTitle: String,
        newArtist: String,
        newAlbum: String,
        newFolderName: String,
        removeWords: String
    ) {
        val selectedTracks = _uiState.value.tracks.filter { it.path in _uiState.value.selectedPaths }
        if (selectedTracks.isEmpty()) return
        viewModelScope.launch {
            _uiState.update { it.copy(isBusy = true, showBatchEditDialog = false, statusMessage = "Updating ${selectedTracks.size} tracks...") }
            val (updatedList, count, warning) = repository.batchEditTracks(
                tracks = selectedTracks,
                newTitle = newTitle,
                newArtist = newArtist,
                newAlbum = newAlbum,
                newFolderName = newFolderName,
                removeWords = removeWords
            )
            val byOldPath = selectedTracks.map { it.path }.zip(updatedList).toMap()
            val newTracks = _uiState.value.tracks.map { byOldPath[it.path] ?: it }
            repository.saveCachedLibrary(newTracks)

            // Update playlists if any file paths changed
            val pathMap = selectedTracks.map { it.path }.zip(updatedList.map { it.path }).toMap()
            val updatedPlaylists = _uiState.value.playlists.map { pl ->
                pl.copy(trackPaths = pl.trackPaths.map { pathMap[it] ?: it })
            }
            playlistStore.saveAll(updatedPlaylists)

            _uiState.update { state ->
                val newGroupKey = when {
                    state.libraryCategory == LibraryCategory.ARTISTS && newArtist.isNotBlank() && state.selectedGroupKey != null -> newArtist.trim()
                    state.libraryCategory == LibraryCategory.ALBUMS && newAlbum.isNotBlank() && state.selectedGroupKey != null -> newAlbum.trim()
                    else -> state.selectedGroupKey
                }
                val newGroupTitle = if (newGroupKey != state.selectedGroupKey) newGroupKey else state.selectedGroupTitle
                state.copy(
                    isBusy = false,
                    tracks = newTracks,
                    playlists = updatedPlaylists,
                    currentTrack = state.currentTrack?.let { byOldPath[it.path] ?: it },
                    selectedGroupKey = newGroupKey,
                    selectedGroupTitle = newGroupTitle,
                    organizePlan = repository.buildOrganizePlan(newTracks, state.renamePattern, state.organizeIntoFolders),
                    selectedPaths = emptySet(),
                    statusMessage = "Updated $count tracks." + (if (warning != null) " ($warning)" else "")
                )
            }
        }
    }

    fun autoUpdateCurrentFromLyrics() {
        val track = _uiState.value.currentTrack ?: return
        val lyrics = _uiState.value.currentLyrics ?: return
        if (!lyrics.hasMatchedTags) return
        saveTrackEdits(
            track = track,
            newBaseFileName = track.file.nameWithoutExtension,
            newFolderName = track.folderName,
            newTitle = lyrics.matchedTitle ?: track.title,
            newArtist = lyrics.matchedArtist ?: track.artist,
            newAlbum = lyrics.matchedAlbum ?: track.album,
            trackNumberRaw = track.trackNumber?.toString() ?: ""
        )
    }

    fun autoUpdateSelectedFromLyrics() {
        val selectedTracks = _uiState.value.tracks.filter { it.path in _uiState.value.selectedPaths }
        if (selectedTracks.isEmpty() || _uiState.value.isBusy) return
        viewModelScope.launch {
            _uiState.update { it.copy(isBusy = true, statusMessage = "Matching lyrics & tags (0/${selectedTracks.size})...") }
            var updatedCount = 0
            val byOldPath = mutableMapOf<String, TrackItem>()

            selectedTracks.forEachIndexed { idx, track ->
                val payload = lyricsRepository.getLyrics(track, forceRefresh = false)
                if (payload != null && payload.hasMatchedTags) {
                    repository.editTrack(
                        track = track,
                        newBaseFileName = track.file.nameWithoutExtension,
                        newFolderName = track.folderName,
                        newTitle = payload.matchedTitle ?: track.title,
                        newArtist = payload.matchedArtist ?: track.artist,
                        newAlbum = payload.matchedAlbum ?: track.album,
                        newTrackNumber = track.trackNumber
                    ).getOrNull()?.let { updated ->
                        byOldPath[track.path] = updated
                        updatedCount++
                    }
                }
                _uiState.update { it.copy(statusMessage = "Auto-tagging (${idx + 1}/${selectedTracks.size})...") }
            }

            val newTracks = _uiState.value.tracks.map { byOldPath[it.path] ?: it }
            repository.saveCachedLibrary(newTracks)
            _uiState.update { state ->
                state.copy(
                    isBusy = false,
                    tracks = newTracks,
                    currentTrack = state.currentTrack?.let { byOldPath[it.path] ?: it },
                    organizePlan = repository.buildOrganizePlan(newTracks, state.renamePattern, state.organizeIntoFolders),
                    selectedPaths = emptySet(),
                    statusMessage = "Auto-updated $updatedCount of ${selectedTracks.size} tracks from LRCLIB."
                )
            }
        }
    }

    fun openCreatePlaylistDialog() {
        _uiState.update { it.copy(showCreatePlaylistDialog = true) }
    }

    fun dismissCreatePlaylistDialog() {
        _uiState.update { it.copy(showCreatePlaylistDialog = false) }
    }

    fun createPlaylist(name: String) {
        val clean = name.trim()
        if (clean.isEmpty()) return
        val newPl = playlistStore.newPlaylist(clean)
        val updated = _uiState.value.playlists + newPl
        playlistStore.saveAll(updated)
        _uiState.update {
            it.copy(
                playlists = updated,
                showCreatePlaylistDialog = false,
                statusMessage = "Created playlist '${newPl.name}'."
            )
        }
    }

    fun deletePlaylist(playlistId: String) {
        val updated = _uiState.value.playlists.filterNot { it.id == playlistId }
        playlistStore.saveAll(updated)
        _uiState.update { state ->
            state.copy(
                playlists = updated,
                selectedGroupKey = if (state.selectedGroupKey == playlistId) null else state.selectedGroupKey,
                selectedGroupTitle = if (state.selectedGroupKey == playlistId) null else state.selectedGroupTitle,
                statusMessage = "Playlist deleted."
            )
        }
    }

    fun openAddToPlaylist(paths: List<String>) {
        if (paths.isEmpty()) return
        _uiState.update { it.copy(showAddToPlaylistDialog = true, pendingPlaylistPaths = paths) }
    }

    fun dismissAddToPlaylist() {
        _uiState.update { it.copy(showAddToPlaylistDialog = false, pendingPlaylistPaths = emptyList()) }
    }

    fun addPendingTracksToPlaylist(playlistId: String) {
        val toAdd = _uiState.value.pendingPlaylistPaths
        if (toAdd.isEmpty()) return
        val updated = _uiState.value.playlists.map { pl ->
            if (pl.id == playlistId) pl.copy(trackPaths = (pl.trackPaths + toAdd).distinct()) else pl
        }
        playlistStore.saveAll(updated)
        val targetName = updated.firstOrNull { it.id == playlistId }?.name ?: "playlist"
        _uiState.update {
            it.copy(
                playlists = updated,
                showAddToPlaylistDialog = false,
                pendingPlaylistPaths = emptyList(),
                selectedPaths = emptySet(),
                statusMessage = "Added ${toAdd.size} track(s) to '$targetName'."
            )
        }
    }

    fun createPlaylistWithPendingTracks(name: String) {
        val clean = name.trim()
        if (clean.isEmpty()) return
        val toAdd = _uiState.value.pendingPlaylistPaths
        val newPl = playlistStore.newPlaylist(clean, toAdd)
        val updated = _uiState.value.playlists + newPl
        playlistStore.saveAll(updated)
        _uiState.update {
            it.copy(
                playlists = updated,
                showAddToPlaylistDialog = false,
                pendingPlaylistPaths = emptyList(),
                selectedPaths = emptySet(),
                statusMessage = "Created '${newPl.name}' with ${toAdd.size} track(s)."
            )
        }
    }

    fun removeTrackFromCurrentPlaylist(path: String) {
        val playlistId = _uiState.value.selectedGroupKey ?: return
        if (_uiState.value.libraryCategory != LibraryCategory.PLAYLISTS) return
        val updated = _uiState.value.playlists.map { pl ->
            if (pl.id == playlistId) pl.copy(trackPaths = pl.trackPaths.filterNot { it == path }) else pl
        }
        playlistStore.saveAll(updated)
        _uiState.update { it.copy(playlists = updated, statusMessage = "Removed from playlist.") }
    }

    fun scanLibrary() {
        if (_uiState.value.isScanning || _uiState.value.isBusy) return
        viewModelScope.launch {
            _uiState.update {
                it.copy(
                    isScanning = true,
                    scannedCount = 0,
                    errorMessage = null,
                    statusMessage = "Scanning music files..."
                )
            }
            try {
                val tracks = repository.scanAllMusic(_uiState.value.tracks) { count ->
                    _uiState.update { it.copy(scannedCount = count) }
                }
                val state = _uiState.value
                val plan = repository.buildOrganizePlan(tracks, state.renamePattern, state.organizeIntoFolders)
                val duplicates = repository.findDuplicates(tracks, state.includeSimilarDuplicates)
                _uiState.update {
                    it.copy(
                        isScanning = false,
                        tracks = tracks,
                        organizePlan = plan,
                        duplicateGroups = duplicates,
                        statusMessage = "Saved ${tracks.size} tracks • ${plan.size} to organize • ${duplicates.size} dupe groups"
                    )
                }
            } catch (e: Exception) {
                _uiState.update { it.copy(isScanning = false, errorMessage = e.message ?: "Scan failed.") }
            }
        }
    }

    fun onPatternChanged(pattern: RenamePattern) {
        val plan = repository.buildOrganizePlan(_uiState.value.tracks, pattern, _uiState.value.organizeIntoFolders)
        _uiState.update { it.copy(renamePattern = pattern, organizePlan = plan) }
    }

    fun onOrganizeFoldersToggled(enabled: Boolean) {
        val plan = repository.buildOrganizePlan(_uiState.value.tracks, _uiState.value.renamePattern, enabled)
        _uiState.update { it.copy(organizeIntoFolders = enabled, organizePlan = plan) }
    }

    fun toggleOrganizeItem(path: String) {
        _uiState.update { state ->
            state.copy(
                organizePlan = state.organizePlan.map {
                    if (it.track.path == path) it.copy(selected = !it.selected) else it
                }
            )
        }
    }

    fun applyOrganizeChanges() {
        val selected = _uiState.value.organizePlan.filter { it.selected }
        if (selected.isEmpty() || _uiState.value.isBusy) return
        viewModelScope.launch {
            _uiState.update { it.copy(isBusy = true, statusMessage = "Organizing files...") }
            val (moved, failed) = repository.applyOrganizePlan(selected)
            _uiState.update {
                it.copy(isBusy = false, statusMessage = "Organized $moved files" + if (failed > 0) " ($failed failed)" else ".")
            }
            scanLibrary()
        }
    }

    fun onIncludeSimilarToggled(enabled: Boolean) {
        _uiState.update { it.copy(includeSimilarDuplicates = enabled) }
        viewModelScope.launch {
            val duplicates = repository.findDuplicates(_uiState.value.tracks, enabled)
            _uiState.update { it.copy(duplicateGroups = duplicates) }
        }
    }

    fun toggleDuplicateDelete(groupId: String, path: String) {
        _uiState.update { state ->
            state.copy(
                duplicateGroups = state.duplicateGroups.map { group ->
                    if (group.id != groupId || path == group.keepPath) group
                    else {
                        val updated = group.deletePaths.toMutableSet()
                        if (!updated.add(path)) updated.remove(path)
                        group.copy(deletePaths = updated)
                    }
                }
            )
        }
    }

    fun deleteSelectedDuplicates() {
        val toDelete = _uiState.value.duplicateGroups.flatMap { it.deletePaths }.distinct()
        if (toDelete.isEmpty() || _uiState.value.isBusy) return
        viewModelScope.launch {
            _uiState.update { it.copy(isBusy = true, statusMessage = "Deleting duplicates...") }
            val (deleted, failed) = repository.deleteFiles(toDelete)
            _uiState.update {
                it.copy(isBusy = false, statusMessage = "Deleted $deleted duplicates" + if (failed > 0) " ($failed failed)" else ".")
            }
            scanLibrary()
        }
    }
}
MUSICTIDY_V4_EOF

cat << 'MUSICTIDY_V4_EOF' > "app/src/main/java/com/example/musictidy/ui/theme/Theme.kt"
package com.example.musictidy.ui.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

// Poweramp OLED Dark palette
val BgBlack = Color(0xFF000000)
val SurfaceCard = Color(0xFF13151B)
val SurfaceElevated = Color(0xFF1C1F28)
val SurfaceMini = Color(0xFF181B24)
val AccentBlue = Color(0xFF6B8FD6)
val AccentTeal = Color(0xFF26E0C7)
val AccentAmber = Color(0xFFFFB74D)
val BadgeAllSongs = Color(0xFF8AA4D6)
val BadgeFolders = Color(0xFF5D8ED6)
val BadgeAlbums = Color(0xFF7B7AD6)
val BadgeArtists = Color(0xFF9178B8)
val BadgePlaylists = Color(0xFF8A5E4B)
val BadgeRecentPlayed = Color(0xFF6B65B8)
val BadgeRecentAdded = Color(0xFF6B8260)
val TextPrimary = Color(0xFFF4F6FA)
val TextSecondary = Color(0xFF98A0B0)
val DangerCoral = Color(0xFFFF6B6B)

private val PowerampColors = darkColorScheme(
    primary = AccentTeal,
    onPrimary = Color(0xFF04221E),
    secondary = AccentAmber,
    onSecondary = Color(0xFF2B1800),
    background = BgBlack,
    onBackground = TextPrimary,
    surface = SurfaceCard,
    onSurface = TextPrimary,
    surfaceVariant = SurfaceElevated,
    onSurfaceVariant = TextSecondary,
    error = DangerCoral,
    onError = Color(0xFF2D0A0A)
)

@Composable
fun MusicTidyTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = PowerampColors,
        content = content
    )
}
MUSICTIDY_V4_EOF

cat << 'MUSICTIDY_V4_EOF' > "gradle/libs.versions.toml"
[versions]
agp = "8.7.3"
kotlin = "2.0.21"
coreKtx = "1.15.0"
lifecycleRuntimeKtx = "2.8.7"
activityCompose = "1.9.3"
composeBom = "2024.12.01"
coroutines = "1.9.0"
media3 = "1.5.1"

[libraries]
androidx-core-ktx = { group = "androidx.core", name = "core-ktx", version.ref = "coreKtx" }
androidx-lifecycle-runtime-ktx = { group = "androidx.lifecycle", name = "lifecycle-runtime-ktx", version.ref = "lifecycleRuntimeKtx" }
androidx-lifecycle-viewmodel-compose = { group = "androidx.lifecycle", name = "lifecycle-viewmodel-compose", version.ref = "lifecycleRuntimeKtx" }
androidx-activity-compose = { group = "androidx.activity", name = "activity-compose", version.ref = "activityCompose" }
androidx-compose-bom = { group = "androidx.compose", name = "compose-bom", version.ref = "composeBom" }
androidx-ui = { group = "androidx.compose.ui", name = "ui" }
androidx-ui-graphics = { group = "androidx.compose.ui", name = "ui-graphics" }
androidx-ui-tooling = { group = "androidx.compose.ui", name = "ui-tooling" }
androidx-ui-tooling-preview = { group = "androidx.compose.ui", name = "ui-tooling-preview" }
androidx-material3 = { group = "androidx.compose.material3", name = "material3" }
androidx-material-icons-extended = { group = "androidx.compose.material", name = "material-icons-extended" }
kotlinx-coroutines-android = { group = "org.jetbrains.kotlinx", name = "kotlinx-coroutines-android", version.ref = "coroutines" }
androidx-media3-exoplayer = { group = "androidx.media3", name = "media3-exoplayer", version.ref = "media3" }
androidx-media3-session = { group = "androidx.media3", name = "media3-session", version.ref = "media3" }

[plugins]
android-application = { id = "com.android.application", version.ref = "agp" }
kotlin-android = { id = "org.jetbrains.kotlin.android", version.ref = "kotlin" }
kotlin-compose = { id = "org.jetbrains.kotlin.plugin.compose", version.ref = "kotlin" }
MUSICTIDY_V4_EOF

git add gradle/libs.versions.toml app/
git commit -m "MusicTidy v4: Playlists, batch edit fix, and LibraryCacheStore fix" || true
git push
echo "Done! Check More -> Actions on GitHub for MusicTidy v4 APK."