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
