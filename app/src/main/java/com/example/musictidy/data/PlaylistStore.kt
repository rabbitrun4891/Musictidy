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
