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
