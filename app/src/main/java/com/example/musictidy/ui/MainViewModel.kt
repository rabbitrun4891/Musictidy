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
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import com.example.musictidy.data.DuplicateGroup
import com.example.musictidy.data.LibraryCategory
import com.example.musictidy.data.LyricsPayload
import com.example.musictidy.data.LyricsRepository
import com.example.musictidy.data.MusicRepository
import com.example.musictidy.data.OrganizeChange
import com.example.musictidy.data.Playlist
import com.example.musictidy.data.PlaylistStore
import com.example.musictidy.data.RenamePattern
import com.example.musictidy.data.TrackGroup
import com.example.musictidy.data.TrackItem
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

enum class TidyTab {
    LIBRARY,
    PLAYER,
    ORGANIZE,
    DUPLICATES
}

data class MainUiState(
    val hasFullAccess: Boolean = false,
    val selectedTab: TidyTab = TidyTab.LIBRARY,
    val libraryCategory: LibraryCategory = LibraryCategory.HOME,
    val selectedGroupKey: String? = null,
    val selectedGroupTitle: String? = null,
    val isScanning: Boolean = false,
    val scannedCount: Int = 0,
    val tracks: List<TrackItem> = emptyList(),
    val playlists: List<Playlist> = emptyList(),
    val showAddToPlaylistDialog: Boolean = false,
    val pendingPlaylistPaths: List<String> = emptyList(),
    val showCreatePlaylistDialog: Boolean = false,
    val searchQuery: String = "",
    // Playback
    val currentTrack: TrackItem? = null,
    val currentArtwork: Bitmap? = null,
    val isPlaying: Boolean = false,
    val positionMs: Long = 0L,
    val durationMs: Long = 0L,
    val shuffleEnabled: Boolean = false,
    val repeatMode: Int = Player.REPEAT_MODE_OFF,
    // Lyrics (autosaved automatically!)
    val showLyricsView: Boolean = false,
    val isLoadingLyrics: Boolean = false,
    val currentLyrics: LyricsPayload? = null,
    val lyricsStatus: String? = null,
    // Editors
    val editingTrack: TrackItem? = null,
    val renamingFolder: TrackGroup? = null,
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
    private val playlistStore = PlaylistStore(application.applicationContext)
    private val lyricsRepository = LyricsRepository(application.applicationContext)
    private val player = ExoPlayer.Builder(application.applicationContext)
        .setAudioAttributes(
            AudioAttributes.Builder()
                .setContentType(C.AUDIO_CONTENT_TYPE_MUSIC)
                .setUsage(C.USAGE_MEDIA)
                .build(),
            true
        )
        .setHandleAudioBecomingNoisy(true)
        .setWakeMode(C.WAKE_MODE_LOCAL)
        .build()

    private val _uiState = MutableStateFlow(MainUiState())
    val uiState: StateFlow<MainUiState> = _uiState.asStateFlow()

    init {
        refreshPermissionState()

        // Load persisted library instantly — no rescan needed every launch!
        val cachedPlaylists = playlistStore.loadAll()
        _uiState.update { it.copy(playlists = cachedPlaylists) }
        val cached = repository.loadCachedLibrary()
        if (cached.isNotEmpty()) {
            _uiState.update {
                it.copy(
                    tracks = cached,
                    organizePlan = repository.buildOrganizePlan(
                        cached,
                        it.renamePattern,
                        it.organizeIntoFolders
                    )
                )
            }
        }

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

    suspend fun loadThumbnail(path: String): Bitmap? = repository.loadAlbumArt(path, maxSizePx = 180)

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

    fun openCategory(category: LibraryCategory) {
        _uiState.update {
            it.copy(
                selectedTab = TidyTab.LIBRARY,
                libraryCategory = category,
                selectedGroupKey = null,
                selectedGroupTitle = null,
                selectedPaths = emptySet()
            )
        }
    }

    fun openGroup(group: TrackGroup) {
        _uiState.update {
            it.copy(
                selectedGroupKey = group.key,
                selectedGroupTitle = group.title,
                selectedPaths = emptySet()
            )
        }
    }

    fun navigateLibraryBack(): Boolean {
        val state = _uiState.value
        return when {
            state.selectedPaths.isNotEmpty() -> {
                clearSelection(); true
            }
            state.selectedGroupKey != null -> {
                _uiState.update { it.copy(selectedGroupKey = null, selectedGroupTitle = null) }; true
            }
            state.libraryCategory != LibraryCategory.HOME -> {
                _uiState.update { it.copy(libraryCategory = LibraryCategory.HOME) }; true
            }
            else -> false
        }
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

        val now = System.currentTimeMillis()
        val updatedTracks = _uiState.value.tracks.map {
            if (it.path == track.path) it.copy(lastPlayedMs = now, playCount = it.playCount + 1) else it
        }
        val updatedCurrent = updatedTracks.firstOrNull { it.path == track.path } ?: track
        repository.saveCachedLibrary(updatedTracks)

        _uiState.update {
            it.copy(
                tracks = updatedTracks,
                currentTrack = updatedCurrent,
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
            val art = repository.loadAlbumArt(track.path, maxSizePx = 600)
            if (_uiState.value.currentTrack?.path == track.path) {
                _uiState.update { it.copy(currentArtwork = art) }
            }
        }

        // Automatically fetch & save .lrc lyrics with zero button tap!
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
            playTrack(current, openPlayerTab = false); return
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
            seekTo(0L); return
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
                        lyricsStatus = if (result == null) "No lyrics found on LRCLIB." else null
                    )
                }
            }
        }
    }

    fun autoFetchAllLyrics() {
        val list = _uiState.value.tracks
        if (list.isEmpty() || _uiState.value.isBusy) return
        viewModelScope.launch {
            _uiState.update { it.copy(isBusy = true, statusMessage = "Auto-saving lyrics (0/${list.size})...") }
            var saved = 0
            list.forEachIndexed { idx, track ->
                val payload = lyricsRepository.getLyrics(track, forceRefresh = false)
                if (payload != null && payload.hasAny) saved++
                if (idx % 3 == 0 || idx == list.lastIndex) {
                    _uiState.update { it.copy(statusMessage = "Auto-saving lyrics (${idx + 1}/${list.size}, found $saved)...") }
                }
            }
            _uiState.update {
                it.copy(isBusy = false, statusMessage = "Lyrics auto-saved for $saved / ${list.size} tracks.")
            }
        }
    }

    fun openEditor(track: TrackItem) {
        _uiState.update { it.copy(editingTrack = track, errorMessage = null) }
    }

    fun dismissEditor() {
        _uiState.update { it.copy(editingTrack = null) }
    }

    fun openFolderRename(group: TrackGroup) {
        _uiState.update { it.copy(renamingFolder = group, errorMessage = null) }
    }

    fun dismissFolderRename() {
        _uiState.update { it.copy(renamingFolder = null) }
    }

    fun saveFolderRename(group: TrackGroup, newFolderName: String) {
        viewModelScope.launch {
            _uiState.update { it.copy(isBusy = true, renamingFolder = null) }
            repository.renameFolder(group.key, newFolderName, _uiState.value.tracks)
                .onSuccess { updatedTracks ->
                    _uiState.update { state ->
                        state.copy(
                            isBusy = false,
                            tracks = updatedTracks,
                            organizePlan = repository.buildOrganizePlan(updatedTracks, state.renamePattern, state.organizeIntoFolders),
                            statusMessage = "Renamed folder to '$newFolderName'."
                        )
                    }
                }
                .onFailure { err ->
                    _uiState.update { it.copy(isBusy = false, errorMessage = err.message ?: "Folder rename failed.") }
                }
        }
    }

    fun saveTrackEdits(
        track: TrackItem,
        newBaseFileName: String,
        newFolderName: String,
        newTitle: String,
        newArtist: String,
        newAlbum: String,
        trackNumberRaw: String
    ) {
        val parsedTrackNum = trackNumberRaw.trim().toIntOrNull()
        viewModelScope.launch {
            _uiState.update { it.copy(isBusy = true, errorMessage = null) }
            repository.editTrack(
                track = track,
                newBaseFileName = newBaseFileName,
                newFolderName = newFolderName,
                newTitle = newTitle,
                newArtist = newArtist,
                newAlbum = newAlbum,
                newTrackNumber = parsedTrackNum
            ).onSuccess { updated ->
                val newTracks = _uiState.value.tracks.map { if (it.path == track.path) updated else it }
                repository.saveCachedLibrary(newTracks)
                _uiState.update { state ->
                    state.copy(
                        isBusy = false,
                        editingTrack = null,
                        tracks = newTracks,
                        currentTrack = if (state.currentTrack?.path == track.path) updated else state.currentTrack,
                        organizePlan = repository.buildOrganizePlan(newTracks, state.renamePattern, state.organizeIntoFolders),
                        statusMessage = "Saved '${updated.title}'."
                    )
                }
                if (_uiState.value.currentTrack?.path == updated.path) {
                    loadLyricsForCurrent(forceRefresh = false)
                }
            }.onFailure { err ->
                _uiState.update { it.copy(isBusy = false, errorMessage = err.message ?: "Failed to save edits.") }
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

    fun applyBatchEdit(
        newTitle: String,
        newArtist: String,
        newAlbum: String,
        newFolderName: String,
        removeWords: String
    ) {
        val selectedTracks = _uiState.value.tracks.filter { it.path in _uiState.value.selectedPaths }
        if (selectedTracks.isEmpty()) return
        viewModelScope.launch {
            _uiState.update { it.copy(isBusy = true, showBatchEditDialog = false, statusMessage = "Updating ${selectedTracks.size} tracks...") }
            val (updatedList, count, warning) = repository.batchEditTracks(
                tracks = selectedTracks,
                newTitle = newTitle,
                newArtist = newArtist,
                newAlbum = newAlbum,
                newFolderName = newFolderName,
                removeWords = removeWords
            )
            val byOldPath = selectedTracks.map { it.path }.zip(updatedList).toMap()
            val newTracks = _uiState.value.tracks.map { byOldPath[it.path] ?: it }
            repository.saveCachedLibrary(newTracks)

            // Update playlists if any file paths changed
            val pathMap = selectedTracks.map { it.path }.zip(updatedList.map { it.path }).toMap()
            val updatedPlaylists = _uiState.value.playlists.map { pl ->
                pl.copy(trackPaths = pl.trackPaths.map { pathMap[it] ?: it })
            }
            playlistStore.saveAll(updatedPlaylists)

            _uiState.update { state ->
                val newGroupKey = when {
                    state.libraryCategory == LibraryCategory.ARTISTS && newArtist.isNotBlank() && state.selectedGroupKey != null -> newArtist.trim()
                    state.libraryCategory == LibraryCategory.ALBUMS && newAlbum.isNotBlank() && state.selectedGroupKey != null -> newAlbum.trim()
                    else -> state.selectedGroupKey
                }
                val newGroupTitle = if (newGroupKey != state.selectedGroupKey) newGroupKey else state.selectedGroupTitle
                state.copy(
                    isBusy = false,
                    tracks = newTracks,
                    playlists = updatedPlaylists,
                    currentTrack = state.currentTrack?.let { byOldPath[it.path] ?: it },
                    selectedGroupKey = newGroupKey,
                    selectedGroupTitle = newGroupTitle,
                    organizePlan = repository.buildOrganizePlan(newTracks, state.renamePattern, state.organizeIntoFolders),
                    selectedPaths = emptySet(),
                    statusMessage = "Updated $count tracks." + (if (warning != null) " ($warning)" else "")
                )
            }
        }
    }

    fun autoUpdateCurrentFromLyrics() {
        val track = _uiState.value.currentTrack ?: return
        val lyrics = _uiState.value.currentLyrics ?: return
        if (!lyrics.hasMatchedTags) return
        saveTrackEdits(
            track = track,
            newBaseFileName = track.file.nameWithoutExtension,
            newFolderName = track.folderName,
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
            val byOldPath = mutableMapOf<String, TrackItem>()

            selectedTracks.forEachIndexed { idx, track ->
                val payload = lyricsRepository.getLyrics(track, forceRefresh = false)
                if (payload != null && payload.hasMatchedTags) {
                    repository.editTrack(
                        track = track,
                        newBaseFileName = track.file.nameWithoutExtension,
                        newFolderName = track.folderName,
                        newTitle = payload.matchedTitle ?: track.title,
                        newArtist = payload.matchedArtist ?: track.artist,
                        newAlbum = payload.matchedAlbum ?: track.album,
                        newTrackNumber = track.trackNumber
                    ).getOrNull()?.let { updated ->
                        byOldPath[track.path] = updated
                        updatedCount++
                    }
                }
                _uiState.update { it.copy(statusMessage = "Auto-tagging (${idx + 1}/${selectedTracks.size})...") }
            }

            val newTracks = _uiState.value.tracks.map { byOldPath[it.path] ?: it }
            repository.saveCachedLibrary(newTracks)
            _uiState.update { state ->
                state.copy(
                    isBusy = false,
                    tracks = newTracks,
                    currentTrack = state.currentTrack?.let { byOldPath[it.path] ?: it },
                    organizePlan = repository.buildOrganizePlan(newTracks, state.renamePattern, state.organizeIntoFolders),
                    selectedPaths = emptySet(),
                    statusMessage = "Auto-updated $updatedCount of ${selectedTracks.size} tracks from LRCLIB."
                )
            }
        }
    }

    fun openCreatePlaylistDialog() {
        _uiState.update { it.copy(showCreatePlaylistDialog = true) }
    }

    fun dismissCreatePlaylistDialog() {
        _uiState.update { it.copy(showCreatePlaylistDialog = false) }
    }

    fun createPlaylist(name: String) {
        val clean = name.trim()
        if (clean.isEmpty()) return
        val newPl = playlistStore.newPlaylist(clean)
        val updated = _uiState.value.playlists + newPl
        playlistStore.saveAll(updated)
        _uiState.update {
            it.copy(
                playlists = updated,
                showCreatePlaylistDialog = false,
                statusMessage = "Created playlist '${newPl.name}'."
            )
        }
    }

    fun deletePlaylist(playlistId: String) {
        val updated = _uiState.value.playlists.filterNot { it.id == playlistId }
        playlistStore.saveAll(updated)
        _uiState.update { state ->
            state.copy(
                playlists = updated,
                selectedGroupKey = if (state.selectedGroupKey == playlistId) null else state.selectedGroupKey,
                selectedGroupTitle = if (state.selectedGroupKey == playlistId) null else state.selectedGroupTitle,
                statusMessage = "Playlist deleted."
            )
        }
    }

    fun openAddToPlaylist(paths: List<String>) {
        if (paths.isEmpty()) return
        _uiState.update { it.copy(showAddToPlaylistDialog = true, pendingPlaylistPaths = paths) }
    }

    fun dismissAddToPlaylist() {
        _uiState.update { it.copy(showAddToPlaylistDialog = false, pendingPlaylistPaths = emptyList()) }
    }

    fun addPendingTracksToPlaylist(playlistId: String) {
        val toAdd = _uiState.value.pendingPlaylistPaths
        if (toAdd.isEmpty()) return
        val updated = _uiState.value.playlists.map { pl ->
            if (pl.id == playlistId) pl.copy(trackPaths = (pl.trackPaths + toAdd).distinct()) else pl
        }
        playlistStore.saveAll(updated)
        val targetName = updated.firstOrNull { it.id == playlistId }?.name ?: "playlist"
        _uiState.update {
            it.copy(
                playlists = updated,
                showAddToPlaylistDialog = false,
                pendingPlaylistPaths = emptyList(),
                selectedPaths = emptySet(),
                statusMessage = "Added ${toAdd.size} track(s) to '$targetName'."
            )
        }
    }

    fun createPlaylistWithPendingTracks(name: String) {
        val clean = name.trim()
        if (clean.isEmpty()) return
        val toAdd = _uiState.value.pendingPlaylistPaths
        val newPl = playlistStore.newPlaylist(clean, toAdd)
        val updated = _uiState.value.playlists + newPl
        playlistStore.saveAll(updated)
        _uiState.update {
            it.copy(
                playlists = updated,
                showAddToPlaylistDialog = false,
                pendingPlaylistPaths = emptyList(),
                selectedPaths = emptySet(),
                statusMessage = "Created '${newPl.name}' with ${toAdd.size} track(s)."
            )
        }
    }

    fun removeTrackFromCurrentPlaylist(path: String) {
        val playlistId = _uiState.value.selectedGroupKey ?: return
        if (_uiState.value.libraryCategory != LibraryCategory.PLAYLISTS) return
        val updated = _uiState.value.playlists.map { pl ->
            if (pl.id == playlistId) pl.copy(trackPaths = pl.trackPaths.filterNot { it == path }) else pl
        }
        playlistStore.saveAll(updated)
        _uiState.update { it.copy(playlists = updated, statusMessage = "Removed from playlist.") }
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
                val tracks = repository.scanAllMusic(_uiState.value.tracks) { count ->
                    _uiState.update { it.copy(scannedCount = count) }
                }
                val state = _uiState.value
                val plan = repository.buildOrganizePlan(tracks, state.renamePattern, state.organizeIntoFolders)
                val duplicates = repository.findDuplicates(tracks, state.includeSimilarDuplicates)
                _uiState.update {
                    it.copy(
                        isScanning = false,
                        tracks = tracks,
                        organizePlan = plan,
                        duplicateGroups = duplicates,
                        statusMessage = "Saved ${tracks.size} tracks • ${plan.size} to organize • ${duplicates.size} dupe groups"
                    )
                }
            } catch (e: Exception) {
                _uiState.update { it.copy(isScanning = false, errorMessage = e.message ?: "Scan failed.") }
            }
        }
    }

    fun onPatternChanged(pattern: RenamePattern) {
        val plan = repository.buildOrganizePlan(_uiState.value.tracks, pattern, _uiState.value.organizeIntoFolders)
        _uiState.update { it.copy(renamePattern = pattern, organizePlan = plan) }
    }

    fun onOrganizeFoldersToggled(enabled: Boolean) {
        val plan = repository.buildOrganizePlan(_uiState.value.tracks, _uiState.value.renamePattern, enabled)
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
                it.copy(isBusy = false, statusMessage = "Organized $moved files" + if (failed > 0) " ($failed failed)" else ".")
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
                it.copy(isBusy = false, statusMessage = "Deleted $deleted duplicates" + if (failed > 0) " ($failed failed)" else ".")
            }
            scanLibrary()
        }
    }
}
