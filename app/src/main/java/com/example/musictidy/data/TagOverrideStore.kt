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
