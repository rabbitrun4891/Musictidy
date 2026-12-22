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
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import com.example.musictidy.data.DuplicateGroup
import com.example.musictidy.data.LyricsPayload
import com.example.musictidy.data.LyricsRepository
import com.example.musictidy.data.MusicRepository
import com.example.musictidy.data.OrganizeChange
import com.example.musictidy.data.RenamePattern
import com.example.musictidy.data.TrackItem
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

enum class TidyTab {
    PLAYER,
    LIBRARY,
    ORGANIZE,
    DUPLICATES
}

data class MainUiState(
    val hasFullAccess: Boolean = false,
    val selectedTab: TidyTab = TidyTab.LIBRARY,
    val isScanning: Boolean = false,
    val scannedCount: Int = 0,
    val tracks: List<TrackItem> = emptyList(),
    val searchQuery: String = "",
    // Playback
    val currentTrack: TrackItem? = null,
    val currentArtwork: Bitmap? = null,
    val isPlaying: Boolean = false,
    val positionMs: Long = 0L,
    val durationMs: Long = 0L,
    val shuffleEnabled: Boolean = false,
    val repeatMode: Int = Player.REPEAT_MODE_OFF,
    // Lyrics
    val showLyricsView: Boolean = false,
    val isLoadingLyrics: Boolean = false,
    val currentLyrics: LyricsPayload? = null,
    val lyricsStatus: String? = null,
    // Editor & Multi-select
    val editingTrack: TrackItem? = null,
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
    private val lyricsRepository = LyricsRepository(application.applicationContext)
    private val player = ExoPlayer.Builder(application.applicationContext).build()

    private val _uiState = MutableStateFlow(MainUiState())
    val uiState: StateFlow<MainUiState> = _uiState.asStateFlow()

    init {
        refreshPermissionState()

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

        // Smooth position ticker for seekbar & synced lyrics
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

        _uiState.update {
            it.copy(
                currentTrack = track,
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
            val art = repository.loadAlbumArt(track.path)
            if (_uiState.value.currentTrack?.path == track.path) {
                _uiState.update { it.copy(currentArtwork = art) }
            }
        }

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
            playTrack(current, openPlayerTab = false)
            return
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
            seekTo(0L)
            return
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
                        lyricsStatus = if (result == null) "No lyrics found on LRCLIB for this track." else null
                    )
                }
            }
        }
    }

    fun openEditor(track: TrackItem) {
        _uiState.update { it.copy(editingTrack = track, errorMessage = null) }
    }

    fun dismissEditor() {
        _uiState.update { it.copy(editingTrack = null) }
    }

    fun saveTrackEdits(
        track: TrackItem,
        newBaseFileName: String,
        newTitle: String,
        newArtist: String,
        newAlbum: String,
        trackNumberRaw: String
    ) {
        val parsedTrackNum = trackNumberRaw.trim().toIntOrNull()
        viewModelScope.launch {
            _uiState.update { it.copy(isBusy = true, errorMessage = null) }
            val result = repository.editTrack(
                track = track,
                newBaseFileName = newBaseFileName,
                newTitle = newTitle,
                newArtist = newArtist,
                newAlbum = newAlbum,
                newTrackNumber = parsedTrackNum
            )
            result.onSuccess { updated ->
                _uiState.update { state ->
                    val newTracks = state.tracks.map { if (it.path == track.path) updated else it }
                    val newCurrent = if (state.currentTrack?.path == track.path) updated else state.currentTrack
                    val newPlan = repository.buildOrganizePlan(
                        newTracks,
                        state.renamePattern,
                        state.organizeIntoFolders
                    )
                    state.copy(
                        isBusy = false,
                        editingTrack = null,
                        tracks = newTracks,
                        currentTrack = newCurrent,
                        organizePlan = newPlan,
                        statusMessage = "Updated '${updated.title}'."
                    )
                }
                if (_uiState.value.currentTrack?.path == updated.path) {
                    loadLyricsForCurrent(forceRefresh = false)
                }
            }.onFailure { err ->
                _uiState.update {
                    it.copy(
                        isBusy = false,
                        errorMessage = err.message ?: "Failed to save track edits."
                    )
                }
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

    fun applyBatchEdit(newArtist: String, newAlbum: String) {
        val selectedTracks = _uiState.value.tracks.filter { it.path in _uiState.value.selectedPaths }
        if (selectedTracks.isEmpty()) return
        if (newArtist.isBlank() && newAlbum.isBlank()) {
            _uiState.update { it.copy(showBatchEditDialog = false) }
            return
        }

        viewModelScope.launch {
            _uiState.update { it.copy(isBusy = true, showBatchEditDialog = false, statusMessage = "Updating ${selectedTracks.size} tracks...") }
            val updatedList = repository.batchEditTags(
                tracks = selectedTracks,
                newArtist = newArtist,
                newAlbum = newAlbum
            )
            val updatedByPath = updatedList.associateBy { it.path }
            _uiState.update { state ->
                val newTracks = state.tracks.map { updatedByPath[it.path] ?: it }
                val newCurrent = state.currentTrack?.let { updatedByPath[it.path] ?: it }
                val newPlan = repository.buildOrganizePlan(newTracks, state.renamePattern, state.organizeIntoFolders)
                state.copy(
                    isBusy = false,
                    tracks = newTracks,
                    currentTrack = newCurrent,
                    organizePlan = newPlan,
                    selectedPaths = emptySet(),
                    statusMessage = "Updated tags on ${updatedList.size} tracks."
                )
            }
        }
    }

    fun autoUpdateCurrentFromLyrics() {
        val track = _uiState.value.currentTrack ?: return
        val lyrics = _uiState.value.currentLyrics ?: return
        if (!lyrics.hasMatchedTags) {
            _uiState.update { it.copy(statusMessage = "No clean tag metadata available from lyrics.") }
            return
        }
        saveTrackEdits(
            track = track,
            newBaseFileName = track.file.nameWithoutExtension,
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
            val updatedByPath = mutableMapOf<String, TrackItem>()

            selectedTracks.forEachIndexed { idx, track ->
                val payload = lyricsRepository.getLyrics(track, forceRefresh = false)
                if (payload != null && payload.hasMatchedTags) {
                    val result = repository.editTrack(
                        track = track,
                        newBaseFileName = track.file.nameWithoutExtension,
                        newTitle = payload.matchedTitle ?: track.title,
                        newArtist = payload.matchedArtist ?: track.artist,
                        newAlbum = payload.matchedAlbum ?: track.album,
                        newTrackNumber = track.trackNumber
                    )
                    result.getOrNull()?.let { updated ->
                        updatedByPath[track.path] = updated
                        updatedCount++
                    }
                }
                _uiState.update { it.copy(statusMessage = "Matching lyrics & tags (${idx + 1}/${selectedTracks.size})...") }
            }

            _uiState.update { state ->
                val newTracks = state.tracks.map { updatedByPath[it.path] ?: it }
                val newCurrent = state.currentTrack?.let { updatedByPath[it.path] ?: it }
                val newPlan = repository.buildOrganizePlan(newTracks, state.renamePattern, state.organizeIntoFolders)
                state.copy(
                    isBusy = false,
                    tracks = newTracks,
                    currentTrack = newCurrent,
                    organizePlan = newPlan,
                    selectedPaths = emptySet(),
                    statusMessage = "Auto-updated $updatedCount of ${selectedTracks.size} tracks from LRCLIB lyrics."
                )
            }
        }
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
                val tracks = repository.scanAllMusic { count ->
                    _uiState.update { it.copy(scannedCount = count) }
                }
                val state = _uiState.value
                val plan = repository.buildOrganizePlan(
                    tracks = tracks,
                    pattern = state.renamePattern,
                    organizeIntoFolders = state.organizeIntoFolders
                )
                val duplicates = repository.findDuplicates(
                    tracks = tracks,
                    includeSimilarByTags = state.includeSimilarDuplicates
                )
                _uiState.update {
                    it.copy(
                        isScanning = false,
                        tracks = tracks,
                        organizePlan = plan,
                        duplicateGroups = duplicates,
                        statusMessage = "Found ${tracks.size} tracks • ${plan.size} to organize • ${duplicates.size} duplicate groups"
                    )
                }
            } catch (e: Exception) {
                _uiState.update {
                    it.copy(
                        isScanning = false,
                        errorMessage = e.message ?: "Scan failed."
                    )
                }
            }
        }
    }

    fun onPatternChanged(pattern: RenamePattern) {
        val plan = repository.buildOrganizePlan(
            tracks = _uiState.value.tracks,
            pattern = pattern,
            organizeIntoFolders = _uiState.value.organizeIntoFolders
        )
        _uiState.update { it.copy(renamePattern = pattern, organizePlan = plan) }
    }

    fun onOrganizeFoldersToggled(enabled: Boolean) {
        val plan = repository.buildOrganizePlan(
            tracks = _uiState.value.tracks,
            pattern = _uiState.value.renamePattern,
            organizeIntoFolders = enabled
        )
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
                it.copy(
                    isBusy = false,
                    statusMessage = "Updated $moved files" + if (failed > 0) " ($failed failed)" else "."
                )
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
                it.copy(
                    isBusy = false,
                    statusMessage = "Deleted $deleted duplicate files" + if (failed > 0) " ($failed failed)" else "."
                )
            }
            scanLibrary()
        }
    }
}
