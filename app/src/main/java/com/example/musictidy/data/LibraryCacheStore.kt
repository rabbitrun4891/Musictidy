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
