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
