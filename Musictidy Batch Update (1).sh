#!/usr/bin/env bash
set -e

echo "Pulling latest changes from GitHub..."
git pull || true

mkdir -p gradle
mkdir -p app/src/main/java/com/example/musictidy/data
mkdir -p app/src/main/java/com/example/musictidy/ui/theme

cat << 'MUSICTIDY_BATCH_EOF' > "app/build.gradle.kts"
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
        versionCode = 2
        versionName = "2.0.0"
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
MUSICTIDY_BATCH_EOF

cat << 'MUSICTIDY_BATCH_EOF' > "app/src/main/AndroidManifest.xml"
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
MUSICTIDY_BATCH_EOF

cat << 'MUSICTIDY_BATCH_EOF' > "app/src/main/java/com/example/musictidy/MainActivity.kt"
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
MUSICTIDY_BATCH_EOF

cat << 'MUSICTIDY_BATCH_EOF' > "app/src/main/java/com/example/musictidy/data/LyricsRepository.kt"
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
MUSICTIDY_BATCH_EOF

cat << 'MUSICTIDY_BATCH_EOF' > "app/src/main/java/com/example/musictidy/data/MusicModels.kt"
package com.example.musictidy.data

import java.io.File

enum class RenamePattern(val label: String, val example: String) {
    ARTIST_TITLE("Artist - Title", "Queen - Bohemian Rhapsody.mp3"),
    TRACK_TITLE("Track - Title", "01 - Bohemian Rhapsody.mp3"),
    ARTIST_ALBUM_TITLE("Artist - Album - Title", "Queen - A Night at the Opera - Bohemian Rhapsody.mp3")
}

data class TrackItem(
    val path: String,
    val name: String,
    val sizeBytes: Long,
    val durationMs: Long,
    val title: String,
    val artist: String,
    val album: String,
    val trackNumber: Int?
) {
    val file: File get() = File(path)
    val extension: String get() = file.extension.lowercase().ifBlank { "mp3" }
    val formatBadge: String get() = extension.uppercase()
}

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
MUSICTIDY_BATCH_EOF

cat << 'MUSICTIDY_BATCH_EOF' > "app/src/main/java/com/example/musictidy/data/MusicRepository.kt"
package com.example.musictidy.data

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import android.media.MediaScannerConnection
import android.os.Environment
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import java.io.FileInputStream
import java.security.MessageDigest
import kotlin.math.abs

class MusicRepository(private val context: Context) {

    private val audioExtensions = setOf("mp3", "m4a", "flac", "wav", "ogg", "opus", "aac", "wma")
    private val overrideStore = TagOverrideStore(context)

    suspend fun scanAllMusic(
        onProgress: (scannedCount: Int) -> Unit
    ): List<TrackItem> = withContext(Dispatchers.IO) {
        val root = Environment.getExternalStorageDirectory()
        val found = mutableListOf<File>()
        val overrides = overrideStore.loadAll()

        collectAudioFiles(root, found)

        val tracks = mutableListOf<TrackItem>()
        val retriever = MediaMetadataRetriever()
        try {
            found.forEachIndexed { index, file ->
                val track = readTrackMetadata(file, retriever, overrides[file.absolutePath])
                if (track != null) tracks.add(track)
                if (index % 10 == 0 || index == found.lastIndex) {
                    onProgress(index + 1)
                }
            }
        } finally {
            runCatching { retriever.release() }
        }
        tracks.sortedBy { it.title.lowercase() }
    }

    suspend fun loadAlbumArt(path: String): Bitmap? = withContext(Dispatchers.IO) {
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(path)
            val bytes = retriever.embeddedPicture ?: return@withContext null
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
        } catch (_: Exception) {
            null
        } finally {
            runCatching { retriever.release() }
        }
    }

    suspend fun editTrack(
        track: TrackItem,
        newBaseFileName: String,
        newTitle: String,
        newArtist: String,
        newAlbum: String,
        newTrackNumber: Int?
    ): Result<TrackItem> = withContext(Dispatchers.IO) {
        runCatching {
            val cleanBase = sanitizeSegment(newBaseFileName).ifBlank { track.file.nameWithoutExtension }
            val currentFile = track.file
            val targetFile = File(currentFile.parentFile, "$cleanBase.${track.extension}")

            var finalFile = currentFile
            if (targetFile.absolutePath != currentFile.absolutePath) {
                require(!targetFile.exists()) { "A file named '${targetFile.name}' already exists." }
                val renamed = currentFile.renameTo(targetFile)
                require(renamed) { "Could not rename file on storage." }
                finalFile = targetFile

                // Keep matching .lrc sidecar synced with renamed audio file
                val oldLrc = File(currentFile.parentFile, "${currentFile.nameWithoutExtension}.lrc")
                if (oldLrc.exists()) {
                    oldLrc.renameTo(File(currentFile.parentFile, "$cleanBase.lrc"))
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
                title = cleanTitle,
                artist = cleanArtist,
                album = cleanAlbum,
                trackNumber = newTrackNumber
            )
        }
    }

    suspend fun batchEditTags(
        tracks: List<TrackItem>,
        newArtist: String?,
        newAlbum: String?
    ): List<TrackItem> = withContext(Dispatchers.IO) {
        val cleanArtist = newArtist?.trim()?.takeIf { it.isNotEmpty() }
        val cleanAlbum = newAlbum?.trim()?.takeIf { it.isNotEmpty() }

        tracks.map { track ->
            val updatedArtist = cleanArtist ?: track.artist
            val updatedAlbum = cleanAlbum ?: track.album
            overrideStore.saveOverride(
                track.path,
                TagOverride(
                    title = track.title,
                    artist = updatedArtist,
                    album = updatedAlbum,
                    trackNumber = track.trackNumber
                )
            )
            track.copy(artist = updatedArtist, album = updatedAlbum)
        }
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
                val ext = child.extension.lowercase()
                if (ext in audioExtensions) {
                    out.add(child)
                }
            }
        }
    }

    private fun readTrackMetadata(
        file: File,
        retriever: MediaMetadataRetriever,
        override: TagOverride?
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

        return TrackItem(
            path = file.absolutePath,
            name = file.name,
            sizeBytes = file.length(),
            durationMs = durationMs,
            title = title,
            artist = artist,
            album = album,
            trackNumber = trackNumber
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

    suspend fun applyOrganizePlan(
        changes: List<OrganizeChange>
    ): Pair<Int, Int> = withContext(Dispatchers.IO) {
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
                    if (oldLrc.exists()) {
                        val newLrc = File(dst.parentFile, "${dst.nameWithoutExtension}.lrc")
                        oldLrc.renameTo(newLrc)
                    }
                    overrideStore.moveKey(src.absolutePath, dst.absolutePath)
                    toScan.add(src.absolutePath)
                    toScan.add(dst.absolutePath)
                } else {
                    failed++
                }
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
                val deletes = sorted.drop(1).map { it.path }.toSet()
                groups.add(
                    DuplicateGroup(
                        id = "exact_$hash",
                        reason = "Exact identical file",
                        tracks = sorted,
                        keepPath = keep.path,
                        deletePaths = deletes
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
                    val deletes = sorted.drop(1).map { it.path }.toSet()
                    groups.add(
                        DuplicateGroup(
                            id = "tag_$key",
                            reason = "Same Artist & Title (different size/format)",
                            tracks = sorted,
                            keepPath = keep.path,
                            deletePaths = deletes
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
            } else {
                failed++
            }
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
MUSICTIDY_BATCH_EOF

cat << 'MUSICTIDY_BATCH_EOF' > "app/src/main/java/com/example/musictidy/data/TagOverrideStore.kt"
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
MUSICTIDY_BATCH_EOF

cat << 'MUSICTIDY_BATCH_EOF' > "app/src/main/java/com/example/musictidy/ui/MainScreen.kt"
package com.example.musictidy.ui

import android.Manifest
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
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
import androidx.compose.material.icons.filled.Album
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.SelectAll
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.DriveFileMove
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.LibraryMusic
import androidx.compose.material.icons.filled.Lyrics
import androidx.compose.material.icons.filled.MusicNote
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Repeat
import androidx.compose.material.icons.filled.RepeatOne
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Shuffle
import androidx.compose.material.icons.filled.SkipNext
import androidx.compose.material.icons.filled.SkipPrevious
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CircularProgressIndicator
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
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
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
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.media3.common.Player
import com.example.musictidy.data.RenamePattern
import com.example.musictidy.data.TrackItem
import com.example.musictidy.ui.theme.AccentAmber
import com.example.musictidy.ui.theme.AccentTeal
import com.example.musictidy.ui.theme.BgObsidian
import com.example.musictidy.ui.theme.SurfaceCharcoal
import com.example.musictidy.ui.theme.SurfaceElevated

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun MainScreen(viewModel: MainViewModel) {
    val state by viewModel.uiState.collectAsState()
    val context = LocalContext.current
    var showDeleteConfirm by remember { mutableStateOf(false) }

    val legacyPermLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions()
    ) {
        viewModel.refreshPermissionState()
    }

    state.editingTrack?.let { track ->
        EditTrackDialog(
            track = track,
            onDismiss = { viewModel.dismissEditor() },
            onSave = { baseName, title, artist, album, trackNum ->
                viewModel.saveTrackEdits(track, baseName, title, artist, album, trackNum)
            }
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
        containerColor = BgObsidian,
        topBar = {
            if (state.selectedTab != TidyTab.PLAYER) {
                TopAppBar(
                    colors = TopAppBarDefaults.topAppBarColors(
                        containerColor = BgObsidian,
                        titleContentColor = MaterialTheme.colorScheme.onBackground
                    ),
                    title = {
                        Text(
                            text = when (state.selectedTab) {
                                TidyTab.LIBRARY -> "MusicTidy"
                                TidyTab.ORGANIZE -> "Organize"
                                TidyTab.DUPLICATES -> "Duplicates"
                                TidyTab.PLAYER -> "Now Playing"
                            },
                            fontWeight = FontWeight.Bold
                        )
                    },
                    actions = {
                        if (state.hasFullAccess) {
                            IconButton(
                                onClick = { viewModel.scanLibrary() },
                                enabled = !state.isScanning && !state.isBusy
                            ) {
                                Icon(Icons.Default.Refresh, contentDescription = "Rescan library")
                            }
                        }
                    }
                )
            }
        },
        bottomBar = {
            if (state.hasFullAccess) {
                Column {
                    // Persistent Poweramp-style mini-player bar (except when already on Player tab)
                    if (state.selectedTab != TidyTab.PLAYER && state.currentTrack != null) {
                        MiniPlayerBar(
                            track = state.currentTrack!!,
                            isPlaying = state.isPlaying,
                            progress = if (state.durationMs > 0L) {
                                (state.positionMs.toFloat() / state.durationMs.toFloat()).coerceIn(0f, 1f)
                            } else 0f,
                            onTap = { viewModel.onTabSelected(TidyTab.PLAYER) },
                            onTogglePlay = { viewModel.togglePlayPause() },
                            onNext = { viewModel.skipNext() }
                        )
                    }
                    NavigationBar(containerColor = SurfaceCharcoal) {
                        NavigationBarItem(
                            selected = state.selectedTab == TidyTab.PLAYER,
                            onClick = { viewModel.onTabSelected(TidyTab.PLAYER) },
                            icon = { Icon(Icons.Default.Album, contentDescription = null) },
                            label = { Text("Player") }
                        )
                        NavigationBarItem(
                            selected = state.selectedTab == TidyTab.LIBRARY,
                            onClick = { viewModel.onTabSelected(TidyTab.LIBRARY) },
                            icon = { Icon(Icons.Default.LibraryMusic, contentDescription = null) },
                            label = { Text("Library") }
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
                            val intent = Intent(
                                Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                                Uri.parse("package:${context.packageName}")
                            )
                            context.startActivity(intent)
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
                    onAutoTagFromLyrics = viewModel::autoUpdateCurrentFromLyrics
                )

                TidyTab.LIBRARY -> LibraryScreen(
                    state = state,
                    onScan = viewModel::scanLibrary,
                    onSearchChanged = viewModel::onSearchQueryChanged,
                    onPlayTrack = { viewModel.playTrack(it, openPlayerTab = true) },
                    onEditTrack = viewModel::openEditor,
                    onToggleSelect = viewModel::toggleTrackSelection,
                    onSelectAll = viewModel::selectAllTracks,
                    onClearSelection = viewModel::clearSelection,
                    onOpenBatchEdit = viewModel::openBatchEditor,
                    onBatchAutoTag = viewModel::autoUpdateSelectedFromLyrics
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
    onAutoTagFromLyrics: () -> Unit
) {
    val track = state.currentTrack
    val bgBrush = Brush.verticalGradient(
        colors = listOf(Color(0xFF1A252C), BgObsidian, BgObsidian)
    )

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(bgBrush)
            .padding(horizontal = 22.dp, vertical = 12.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        // Top control strip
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
                    IconButton(onClick = onEditTrack) {
                        Icon(Icons.Default.Edit, contentDescription = "Edit track", tint = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    if (state.showLyricsView) {
                        if (state.currentLyrics?.hasMatchedTags == true) {
                            IconButton(onClick = onAutoTagFromLyrics) {
                                Icon(Icons.Default.AutoAwesome, contentDescription = "Auto-update tags from lyrics", tint = AccentAmber)
                            }
                        }
                        IconButton(onClick = onRefreshLyrics) {
                            Icon(Icons.Default.Refresh, contentDescription = "Refresh lyrics", tint = AccentTeal)
                        }
                    }
                    IconButton(onClick = onToggleLyrics) {
                        Icon(
                            imageVector = Icons.Default.Lyrics,
                            contentDescription = "Toggle lyrics",
                            tint = if (state.showLyricsView) AccentTeal else MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                }
            }
        }

        if (track == null) {
            Box(modifier = Modifier.weight(1f), contentAlignment = Alignment.Center) {
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Icon(
                        Icons.Default.Album,
                        contentDescription = null,
                        modifier = Modifier.size(96.dp),
                        tint = SurfaceElevated
                    )
                    Text(
                        "Scan your Library and tap a track to play",
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        textAlign = TextAlign.Center
                    )
                }
            }
            return
        }

        Spacer(modifier = Modifier.height(10.dp))

        // Main center stage: Album Art OR Synced Lyrics
        Box(
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth(),
            contentAlignment = Alignment.Center
        ) {
            if (state.showLyricsView) {
                LyricsPanel(
                    state = state,
                    onSeek = onSeek
                )
            } else {
                Surface(
                    modifier = Modifier
                        .fillMaxWidth(0.92f)
                        .aspectRatio(1f)
                        .clip(RoundedCornerShape(22.dp))
                        .clickable { onToggleLyrics() },
                    color = SurfaceElevated,
                    tonalElevation = 8.dp
                ) {
                    if (state.currentArtwork != null) {
                        Image(
                            bitmap = state.currentArtwork.asImageBitmap(),
                            contentDescription = "Album artwork",
                            contentScale = ContentScale.Crop,
                            modifier = Modifier.fillMaxSize()
                        )
                    } else {
                        Box(contentAlignment = Alignment.Center, modifier = Modifier.fillMaxSize()) {
                            Icon(
                                Icons.Default.MusicNote,
                                contentDescription = null,
                                modifier = Modifier.size(96.dp),
                                tint = AccentTeal.copy(alpha = 0.6f)
                            )
                        }
                    }
                }
            }
        }

        Spacer(modifier = Modifier.height(18.dp))

        // Track Title + Artist + Format Badge
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = track.title,
                    style = MaterialTheme.typography.headlineSmall,
                    fontWeight = FontWeight.Bold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                Text(
                    text = "${track.artist} • ${track.album}",
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
            Spacer(modifier = Modifier.width(10.dp))
            Surface(
                color = SurfaceElevated,
                shape = RoundedCornerShape(8.dp)
            ) {
                Text(
                    text = track.formatBadge,
                    modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
                    style = MaterialTheme.typography.labelSmall,
                    color = AccentAmber,
                    fontWeight = FontWeight.Bold
                )
            }
        }

        Spacer(modifier = Modifier.height(14.dp))

        // Seekbar
        val maxDur = state.durationMs.coerceAtLeast(1L).toFloat()
        Slider(
            value = state.positionMs.coerceIn(0L, maxDur.toLong()).toFloat(),
            onValueChange = { onSeek(it.toLong()) },
            valueRange = 0f..maxDur,
            colors = SliderDefaults.colors(
                thumbColor = AccentTeal,
                activeTrackColor = AccentTeal,
                inactiveTrackColor = SurfaceElevated
            )
        )
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            Text(formatTime(state.positionMs), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Text(formatTime(state.durationMs), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }

        Spacer(modifier = Modifier.height(8.dp))

        // Poweramp-style transport buttons
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceEvenly,
            verticalAlignment = Alignment.CenterVertically
        ) {
            IconButton(onClick = onToggleShuffle) {
                Icon(
                    Icons.Default.Shuffle,
                    contentDescription = "Shuffle",
                    tint = if (state.shuffleEnabled) AccentTeal else MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
            IconButton(onClick = onPrev, modifier = Modifier.size(52.dp)) {
                Icon(Icons.Default.SkipPrevious, contentDescription = "Previous", modifier = Modifier.size(36.dp))
            }
            Surface(
                modifier = Modifier
                    .size(72.dp)
                    .clip(CircleShape)
                    .clickable { onTogglePlay() },
                color = AccentTeal,
                shape = CircleShape
            ) {
                Box(contentAlignment = Alignment.Center) {
                    Icon(
                        imageVector = if (state.isPlaying) Icons.Default.Pause else Icons.Default.PlayArrow,
                        contentDescription = if (state.isPlaying) "Pause" else "Play",
                        tint = Color(0xFF04221E),
                        modifier = Modifier.size(40.dp)
                    )
                }
            }
            IconButton(onClick = onNext, modifier = Modifier.size(52.dp)) {
                Icon(Icons.Default.SkipNext, contentDescription = "Next", modifier = Modifier.size(36.dp))
            }
            IconButton(onClick = onCycleRepeat) {
                Icon(
                    imageVector = if (state.repeatMode == Player.REPEAT_MODE_ONE) Icons.Default.RepeatOne else Icons.Default.Repeat,
                    contentDescription = "Repeat",
                    tint = if (state.repeatMode != Player.REPEAT_MODE_OFF) AccentTeal else MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }
        Spacer(modifier = Modifier.height(8.dp))
    }
}

@Composable
private fun LyricsPanel(
    state: MainUiState,
    onSeek: (Long) -> Unit
) {
    val lyrics = state.currentLyrics
    if (state.isLoadingLyrics) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
            CircularProgressIndicator(color = AccentTeal)
            Text("Fetching lyrics from LRCLIB...", color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        return
    }
    if (lyrics == null || !lyrics.hasAny) {
        Text(
            text = state.lyricsStatus ?: "No lyrics loaded yet.",
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.Center
        )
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
            item {
                Text(
                    text = "Synced • ${lyrics.source}",
                    style = MaterialTheme.typography.labelSmall,
                    color = AccentAmber
                )
            }
            itemsIndexed(lyrics.syncedLines) { index, line ->
                val isActive = index == activeIndex
                Text(
                    text = line.text,
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { onSeek(line.timeMs) }
                        .padding(horizontal = 8.dp, vertical = 2.dp),
                    textAlign = TextAlign.Center,
                    style = if (isActive) MaterialTheme.typography.titleLarge else MaterialTheme.typography.bodyLarge,
                    fontWeight = if (isActive) FontWeight.Bold else FontWeight.Normal,
                    color = if (isActive) AccentTeal else MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.65f)
                )
            }
        }
    } else {
        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            item {
                Text(
                    text = "Plain lyrics • ${lyrics.source}",
                    style = MaterialTheme.typography.labelSmall,
                    color = AccentAmber
                )
            }
            item {
                Text(
                    text = lyrics.plainText.orEmpty(),
                    style = MaterialTheme.typography.bodyLarge,
                    color = MaterialTheme.colorScheme.onBackground,
                    lineHeight = 26.sp
                )
            }
        }
    }
}

@Composable
private fun MiniPlayerBar(
    track: TrackItem,
    isPlaying: Boolean,
    progress: Float,
    onTap: () -> Unit,
    onTogglePlay: () -> Unit,
    onNext: () -> Unit
) {
    Surface(
        color = SurfaceElevated,
        modifier = Modifier
            .fillMaxWidth()
            .clickable { onTap() }
    ) {
        Column {
            LinearProgressIndicator(
                progress = { progress },
                modifier = Modifier
                    .fillMaxWidth()
                    .height(2.dp),
                color = AccentTeal,
                trackColor = SurfaceCharcoal
            )
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 14.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Surface(
                    color = SurfaceCharcoal,
                    shape = RoundedCornerShape(8.dp),
                    modifier = Modifier.size(40.dp)
                ) {
                    Box(contentAlignment = Alignment.Center) {
                        Icon(Icons.Default.MusicNote, contentDescription = null, tint = AccentTeal, modifier = Modifier.size(20.dp))
                    }
                }
                Spacer(modifier = Modifier.width(12.dp))
                Column(modifier = Modifier.weight(1f)) {
                    Text(track.title, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(track.artist, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                IconButton(onClick = onTogglePlay) {
                    Icon(if (isPlaying) Icons.Default.Pause else Icons.Default.PlayArrow, contentDescription = "Play or pause")
                }
                IconButton(onClick = onNext) {
                    Icon(Icons.Default.SkipNext, contentDescription = "Next")
                }
            }
        }
    }
}

@Composable
private fun LibraryScreen(
    state: MainUiState,
    onScan: () -> Unit,
    onSearchChanged: (String) -> Unit,
    onPlayTrack: (TrackItem) -> Unit,
    onEditTrack: (TrackItem) -> Unit,
    onToggleSelect: (String) -> Unit,
    onSelectAll: (List<TrackItem>) -> Unit,
    onClearSelection: () -> Unit,
    onOpenBatchEdit: () -> Unit,
    onBatchAutoTag: () -> Unit
) {
    val filtered = remember(state.tracks, state.searchQuery) {
        val q = state.searchQuery.trim().lowercase()
        if (q.isEmpty()) state.tracks
        else state.tracks.filter {
            it.title.lowercase().contains(q) ||
                it.artist.lowercase().contains(q) ||
                it.album.lowercase().contains(q) ||
                it.name.lowercase().contains(q)
        }
    }
    val hasSelection = state.selectedPaths.isNotEmpty()

    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = 16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        state.statusMessage?.let {
            Text(it, style = MaterialTheme.typography.labelMedium, color = AccentTeal)
        }
        state.errorMessage?.let {
            Text(it, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.error)
        }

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
                        Text(
                            "${state.selectedPaths.size} selected",
                            style = MaterialTheme.typography.titleSmall,
                            color = AccentTeal,
                            fontWeight = FontWeight.Bold
                        )
                        Row {
                            IconButton(onClick = { onSelectAll(filtered) }) {
                                Icon(Icons.Default.SelectAll, contentDescription = "Select all")
                            }
                            IconButton(onClick = onClearSelection) {
                                Icon(Icons.Default.Close, contentDescription = "Clear selection")
                            }
                        }
                    }
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Button(
                            onClick = onOpenBatchEdit,
                            modifier = Modifier.weight(1f),
                            enabled = !state.isBusy
                        ) {
                            Icon(Icons.Default.Edit, contentDescription = null, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Batch Edit")
                        }
                        Button(
                            onClick = onBatchAutoTag,
                            modifier = Modifier.weight(1f),
                            enabled = !state.isBusy
                        ) {
                            Icon(Icons.Default.AutoAwesome, contentDescription = null, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Auto-Tag")
                        }
                    }
                }
            }
        } else {
            OutlinedTextField(
                value = state.searchQuery,
                onValueChange = onSearchChanged,
                modifier = Modifier.fillMaxWidth(),
                placeholder = { Text("Search title, artist, album...") },
                leadingIcon = { Icon(Icons.Default.Search, contentDescription = null) },
                singleLine = true,
                shape = RoundedCornerShape(14.dp)
            )

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Button(
                    onClick = onScan,
                    modifier = Modifier.weight(1f),
                    enabled = !state.isScanning && !state.isBusy
                ) {
                    if (state.isScanning) {
                        CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp, color = Color(0xFF04221E))
                        Spacer(modifier = Modifier.size(8.dp))
                        Text("Scanning (${state.scannedCount})...")
                    } else {
                        Text(if (state.tracks.isEmpty()) "Scan Music Files" else "Rescan (${state.tracks.size})")
                    }
                }
                if (filtered.isNotEmpty()) {
                    TextButton(onClick = { onSelectAll(filtered) }) {
                        Text("Select")
                    }
                }
            }
        }

        LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(filtered, key = { it.path }) { track ->
                val isCurrent = state.currentTrack?.path == track.path
                val isSelected = track.path in state.selectedPaths
                Card(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable {
                            if (hasSelection) onToggleSelect(track.path) else onPlayTrack(track)
                        },
                    colors = CardDefaults.cardColors(
                        containerColor = if (isSelected || isCurrent) SurfaceElevated else SurfaceCharcoal
                    )
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 8.dp, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Checkbox(
                            checked = isSelected,
                            onCheckedChange = { onToggleSelect(track.path) }
                        )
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
                            Text(
                                text = "${track.formatBadge} • ${formatSize(track.sizeBytes)} • ${track.name}",
                                style = MaterialTheme.typography.labelSmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.75f),
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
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
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = 16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        FlowRow(
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            RenamePattern.entries.forEach { pattern ->
                FilterChip(
                    selected = state.renamePattern == pattern,
                    onClick = { onPatternChanged(pattern) },
                    label = { Text(pattern.label) }
                )
            }
        }

        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            Text("Sort into Music/Artist/Album folders", style = MaterialTheme.typography.bodyMedium)
            Switch(checked = state.organizeIntoFolders, onCheckedChange = onToggleFolders)
        }

        Button(
            onClick = onApply,
            modifier = Modifier.fillMaxWidth(),
            enabled = selectedCount > 0 && !state.isBusy
        ) {
            Icon(Icons.Default.DriveFileMove, contentDescription = null, modifier = Modifier.size(18.dp))
            Spacer(modifier = Modifier.size(8.dp))
            Text("Apply ($selectedCount files)")
        }

        LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(state.organizePlan, key = { it.track.path }) { change ->
                Card(
                    modifier = Modifier.fillMaxWidth(),
                    colors = CardDefaults.cardColors(containerColor = SurfaceCharcoal)
                ) {
                    Row(
                        modifier = Modifier.padding(8.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Checkbox(
                            checked = change.selected,
                            onCheckedChange = { onToggleItem(change.track.path) }
                        )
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
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = 16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            Text("Also match same Artist + Title", style = MaterialTheme.typography.bodyMedium)
            Switch(checked = state.includeSimilarDuplicates, onCheckedChange = onToggleSimilar)
        }

        Button(
            onClick = onDeleteClick,
            modifier = Modifier.fillMaxWidth(),
            enabled = deleteCount > 0 && !state.isBusy
        ) {
            Icon(Icons.Default.Delete, contentDescription = null, modifier = Modifier.size(18.dp))
            Spacer(modifier = Modifier.size(8.dp))
            Text("Delete Selected ($deleteCount)")
        }

        LazyColumn(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            items(state.duplicateGroups, key = { it.id }) { group ->
                Card(
                    modifier = Modifier.fillMaxWidth(),
                    colors = CardDefaults.cardColors(containerColor = SurfaceCharcoal)
                ) {
                    Column(
                        modifier = Modifier.padding(12.dp),
                        verticalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        Text(group.reason, style = MaterialTheme.typography.labelMedium, color = AccentAmber)
                        group.tracks.forEach { track ->
                            val isKeep = track.path == group.keepPath
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Checkbox(
                                    checked = !isKeep && track.path in group.deletePaths,
                                    onCheckedChange = { onToggleDelete(group.id, track.path) },
                                    enabled = !isKeep
                                )
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(
                                        text = (if (isKeep) "[KEEP] " else "") + track.name,
                                        style = MaterialTheme.typography.bodySmall,
                                        fontWeight = if (isKeep) FontWeight.SemiBold else FontWeight.Normal,
                                        color = if (isKeep) AccentTeal else MaterialTheme.colorScheme.onSurface,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                    Text(
                                        text = "${formatSize(track.sizeBytes)} • ${track.path}",
                                        style = MaterialTheme.typography.labelSmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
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
    onSave: (String, String, String, String, String) -> Unit
) {
    var fileName by remember(track.path) { mutableStateOf(track.file.nameWithoutExtension) }
    var title by remember(track.path) { mutableStateOf(track.title) }
    var artist by remember(track.path) { mutableStateOf(track.artist) }
    var album by remember(track.path) { mutableStateOf(track.album) }
    var trackNum by remember(track.path) { mutableStateOf(track.trackNumber?.toString() ?: "") }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Edit & Rename Track") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(
                    value = fileName,
                    onValueChange = { fileName = it },
                    label = { Text("File name (.${track.extension})") },
                    singleLine = true
                )
                OutlinedTextField(
                    value = title,
                    onValueChange = { title = it },
                    label = { Text("Title") },
                    singleLine = true
                )
                OutlinedTextField(
                    value = artist,
                    onValueChange = { artist = it },
                    label = { Text("Artist") },
                    singleLine = true
                )
                OutlinedTextField(
                    value = album,
                    onValueChange = { album = it },
                    label = { Text("Album") },
                    singleLine = true
                )
                OutlinedTextField(
                    value = trackNum,
                    onValueChange = { trackNum = it },
                    label = { Text("Track # (optional)") },
                    singleLine = true
                )
            }
        },
        confirmButton = {
            TextButton(onClick = { onSave(fileName, title, artist, album, trackNum) }) {
                Text("Save", color = AccentTeal)
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("Cancel") }
        }
    )
}

@Composable
private fun BatchEditDialog(
    count: Int,
    onDismiss: () -> Unit,
    onApply: (String, String) -> Unit
) {
    var artist by remember { mutableStateOf("") }
    var album by remember { mutableStateOf("") }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Batch Edit ($count tracks)") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(
                    "Leave a field blank to keep each track's existing value.",
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
                OutlinedTextField(
                    value = artist,
                    onValueChange = { artist = it },
                    label = { Text("Artist (optional)") },
                    singleLine = true
                )
                OutlinedTextField(
                    value = album,
                    onValueChange = { album = it },
                    label = { Text("Album (optional)") },
                    singleLine = true
                )
            }
        },
        confirmButton = {
            TextButton(onClick = { onApply(artist, album) }) {
                Text("Apply", color = AccentTeal)
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("Cancel") }
        }
    )
}

@Composable
private fun PermissionPrompt(onGrantClick: () -> Unit) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(24.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp, Alignment.CenterVertically),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Icon(Icons.Default.MusicNote, contentDescription = null, modifier = Modifier.size(64.dp), tint = AccentTeal)
        Text("File Access Needed", style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
        Text(
            "Grant file access so MusicTidy can play, rename, edit, organize, and remove duplicate audio files on your device.",
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.Center
        )
        Button(onClick = onGrantClick) {
            Text("Grant File Access")
        }
    }
}

private fun formatSize(bytes: Long): String {
    val mb = bytes / (1024.0 * 1024.0)
    return if (mb >= 1.0) String.format("%.1f MB", mb) else "${bytes / 1024} KB"
}

private fun formatTime(ms: Long): String {
    val totalSec = (ms / 1000L).coerceAtLeast(0L)
    val mins = totalSec / 60L
    val secs = totalSec % 60L
    return String.format("%d:%02d", mins, secs)
}
MUSICTIDY_BATCH_EOF

cat << 'MUSICTIDY_BATCH_EOF' > "app/src/main/java/com/example/musictidy/ui/MainViewModel.kt"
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
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import com.example.musictidy.data.DuplicateGroup
import com.example.musictidy.data.LyricsPayload
import com.example.musictidy.data.LyricsRepository
import com.example.musictidy.data.MusicRepository
import com.example.musictidy.data.OrganizeChange
import com.example.musictidy.data.RenamePattern
import com.example.musictidy.data.TrackItem
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

enum class TidyTab {
    PLAYER,
    LIBRARY,
    ORGANIZE,
    DUPLICATES
}

data class MainUiState(
    val hasFullAccess: Boolean = false,
    val selectedTab: TidyTab = TidyTab.LIBRARY,
    val isScanning: Boolean = false,
    val scannedCount: Int = 0,
    val tracks: List<TrackItem> = emptyList(),
    val searchQuery: String = "",
    // Playback
    val currentTrack: TrackItem? = null,
    val currentArtwork: Bitmap? = null,
    val isPlaying: Boolean = false,
    val positionMs: Long = 0L,
    val durationMs: Long = 0L,
    val shuffleEnabled: Boolean = false,
    val repeatMode: Int = Player.REPEAT_MODE_OFF,
    // Lyrics
    val showLyricsView: Boolean = false,
    val isLoadingLyrics: Boolean = false,
    val currentLyrics: LyricsPayload? = null,
    val lyricsStatus: String? = null,
    // Editor & Multi-select
    val editingTrack: TrackItem? = null,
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
    private val lyricsRepository = LyricsRepository(application.applicationContext)
    private val player = ExoPlayer.Builder(application.applicationContext).build()

    private val _uiState = MutableStateFlow(MainUiState())
    val uiState: StateFlow<MainUiState> = _uiState.asStateFlow()

    init {
        refreshPermissionState()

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

        // Smooth position ticker for seekbar & synced lyrics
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

        _uiState.update {
            it.copy(
                currentTrack = track,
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
            val art = repository.loadAlbumArt(track.path)
            if (_uiState.value.currentTrack?.path == track.path) {
                _uiState.update { it.copy(currentArtwork = art) }
            }
        }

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
            playTrack(current, openPlayerTab = false)
            return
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
            seekTo(0L)
            return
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
                        lyricsStatus = if (result == null) "No lyrics found on LRCLIB for this track." else null
                    )
                }
            }
        }
    }

    fun openEditor(track: TrackItem) {
        _uiState.update { it.copy(editingTrack = track, errorMessage = null) }
    }

    fun dismissEditor() {
        _uiState.update { it.copy(editingTrack = null) }
    }

    fun saveTrackEdits(
        track: TrackItem,
        newBaseFileName: String,
        newTitle: String,
        newArtist: String,
        newAlbum: String,
        trackNumberRaw: String
    ) {
        val parsedTrackNum = trackNumberRaw.trim().toIntOrNull()
        viewModelScope.launch {
            _uiState.update { it.copy(isBusy = true, errorMessage = null) }
            val result = repository.editTrack(
                track = track,
                newBaseFileName = newBaseFileName,
                newTitle = newTitle,
                newArtist = newArtist,
                newAlbum = newAlbum,
                newTrackNumber = parsedTrackNum
            )
            result.onSuccess { updated ->
                _uiState.update { state ->
                    val newTracks = state.tracks.map { if (it.path == track.path) updated else it }
                    val newCurrent = if (state.currentTrack?.path == track.path) updated else state.currentTrack
                    val newPlan = repository.buildOrganizePlan(
                        newTracks,
                        state.renamePattern,
                        state.organizeIntoFolders
                    )
                    state.copy(
                        isBusy = false,
                        editingTrack = null,
                        tracks = newTracks,
                        currentTrack = newCurrent,
                        organizePlan = newPlan,
                        statusMessage = "Updated '${updated.title}'."
                    )
                }
                if (_uiState.value.currentTrack?.path == updated.path) {
                    loadLyricsForCurrent(forceRefresh = false)
                }
            }.onFailure { err ->
                _uiState.update {
                    it.copy(
                        isBusy = false,
                        errorMessage = err.message ?: "Failed to save track edits."
                    )
                }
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

    fun applyBatchEdit(newArtist: String, newAlbum: String) {
        val selectedTracks = _uiState.value.tracks.filter { it.path in _uiState.value.selectedPaths }
        if (selectedTracks.isEmpty()) return
        if (newArtist.isBlank() && newAlbum.isBlank()) {
            _uiState.update { it.copy(showBatchEditDialog = false) }
            return
        }

        viewModelScope.launch {
            _uiState.update { it.copy(isBusy = true, showBatchEditDialog = false, statusMessage = "Updating ${selectedTracks.size} tracks...") }
            val updatedList = repository.batchEditTags(
                tracks = selectedTracks,
                newArtist = newArtist,
                newAlbum = newAlbum
            )
            val updatedByPath = updatedList.associateBy { it.path }
            _uiState.update { state ->
                val newTracks = state.tracks.map { updatedByPath[it.path] ?: it }
                val newCurrent = state.currentTrack?.let { updatedByPath[it.path] ?: it }
                val newPlan = repository.buildOrganizePlan(newTracks, state.renamePattern, state.organizeIntoFolders)
                state.copy(
                    isBusy = false,
                    tracks = newTracks,
                    currentTrack = newCurrent,
                    organizePlan = newPlan,
                    selectedPaths = emptySet(),
                    statusMessage = "Updated tags on ${updatedList.size} tracks."
                )
            }
        }
    }

    fun autoUpdateCurrentFromLyrics() {
        val track = _uiState.value.currentTrack ?: return
        val lyrics = _uiState.value.currentLyrics ?: return
        if (!lyrics.hasMatchedTags) {
            _uiState.update { it.copy(statusMessage = "No clean tag metadata available from lyrics.") }
            return
        }
        saveTrackEdits(
            track = track,
            newBaseFileName = track.file.nameWithoutExtension,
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
            val updatedByPath = mutableMapOf<String, TrackItem>()

            selectedTracks.forEachIndexed { idx, track ->
                val payload = lyricsRepository.getLyrics(track, forceRefresh = false)
                if (payload != null && payload.hasMatchedTags) {
                    val result = repository.editTrack(
                        track = track,
                        newBaseFileName = track.file.nameWithoutExtension,
                        newTitle = payload.matchedTitle ?: track.title,
                        newArtist = payload.matchedArtist ?: track.artist,
                        newAlbum = payload.matchedAlbum ?: track.album,
                        newTrackNumber = track.trackNumber
                    )
                    result.getOrNull()?.let { updated ->
                        updatedByPath[track.path] = updated
                        updatedCount++
                    }
                }
                _uiState.update { it.copy(statusMessage = "Matching lyrics & tags (${idx + 1}/${selectedTracks.size})...") }
            }

            _uiState.update { state ->
                val newTracks = state.tracks.map { updatedByPath[it.path] ?: it }
                val newCurrent = state.currentTrack?.let { updatedByPath[it.path] ?: it }
                val newPlan = repository.buildOrganizePlan(newTracks, state.renamePattern, state.organizeIntoFolders)
                state.copy(
                    isBusy = false,
                    tracks = newTracks,
                    currentTrack = newCurrent,
                    organizePlan = newPlan,
                    selectedPaths = emptySet(),
                    statusMessage = "Auto-updated $updatedCount of ${selectedTracks.size} tracks from LRCLIB lyrics."
                )
            }
        }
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
                val tracks = repository.scanAllMusic { count ->
                    _uiState.update { it.copy(scannedCount = count) }
                }
                val state = _uiState.value
                val plan = repository.buildOrganizePlan(
                    tracks = tracks,
                    pattern = state.renamePattern,
                    organizeIntoFolders = state.organizeIntoFolders
                )
                val duplicates = repository.findDuplicates(
                    tracks = tracks,
                    includeSimilarByTags = state.includeSimilarDuplicates
                )
                _uiState.update {
                    it.copy(
                        isScanning = false,
                        tracks = tracks,
                        organizePlan = plan,
                        duplicateGroups = duplicates,
                        statusMessage = "Found ${tracks.size} tracks • ${plan.size} to organize • ${duplicates.size} duplicate groups"
                    )
                }
            } catch (e: Exception) {
                _uiState.update {
                    it.copy(
                        isScanning = false,
                        errorMessage = e.message ?: "Scan failed."
                    )
                }
            }
        }
    }

    fun onPatternChanged(pattern: RenamePattern) {
        val plan = repository.buildOrganizePlan(
            tracks = _uiState.value.tracks,
            pattern = pattern,
            organizeIntoFolders = _uiState.value.organizeIntoFolders
        )
        _uiState.update { it.copy(renamePattern = pattern, organizePlan = plan) }
    }

    fun onOrganizeFoldersToggled(enabled: Boolean) {
        val plan = repository.buildOrganizePlan(
            tracks = _uiState.value.tracks,
            pattern = _uiState.value.renamePattern,
            organizeIntoFolders = enabled
        )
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
                it.copy(
                    isBusy = false,
                    statusMessage = "Updated $moved files" + if (failed > 0) " ($failed failed)" else "."
                )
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
                it.copy(
                    isBusy = false,
                    statusMessage = "Deleted $deleted duplicate files" + if (failed > 0) " ($failed failed)" else "."
                )
            }
            scanLibrary()
        }
    }
}
MUSICTIDY_BATCH_EOF

cat << 'MUSICTIDY_BATCH_EOF' > "app/src/main/java/com/example/musictidy/ui/theme/Theme.kt"
package com.example.musictidy.ui.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

// Poweramp-inspired dark OLED aesthetic
val BgObsidian = Color(0xFF0C0E12)
val SurfaceCharcoal = Color(0xFF151820)
val SurfaceElevated = Color(0xFF1E222D)
val SurfaceHighlight = Color(0xFF282D3B)
val AccentTeal = Color(0xFF26E0C7)
val AccentAmber = Color(0xFFFFB74D)
val TextPrimary = Color(0xFFF3F5F8)
val TextSecondary = Color(0xFF9AA3B2)
val DangerCoral = Color(0xFFFF6B6B)

private val PowerampDarkColors = darkColorScheme(
    primary = AccentTeal,
    onPrimary = Color(0xFF04221E),
    secondary = AccentAmber,
    onSecondary = Color(0xFF2B1800),
    background = BgObsidian,
    onBackground = TextPrimary,
    surface = SurfaceCharcoal,
    onSurface = TextPrimary,
    surfaceVariant = SurfaceElevated,
    onSurfaceVariant = TextSecondary,
    error = DangerCoral,
    onError = Color(0xFF2D0A0A)
)

@Composable
fun MusicTidyTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = PowerampDarkColors,
        content = content
    )
}
MUSICTIDY_BATCH_EOF

cat << 'MUSICTIDY_BATCH_EOF' > "gradle/libs.versions.toml"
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
MUSICTIDY_BATCH_EOF

git add gradle/libs.versions.toml app/
git commit -m "Add batch track editing and auto-tag from LRCLIB lyrics" || true
git push
echo "Done! Check More -> Actions on GitHub for MusicTidy APK."