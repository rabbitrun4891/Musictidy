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
