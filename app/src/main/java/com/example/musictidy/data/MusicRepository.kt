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
