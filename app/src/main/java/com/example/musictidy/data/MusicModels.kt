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
}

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
