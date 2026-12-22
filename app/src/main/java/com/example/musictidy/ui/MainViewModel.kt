package com.example.musictidy.ui

import android.Manifest
import android.app.Application
import android.content.pm.PackageManager
import android.os.Build
import android.os.Environment
import androidx.core.content.ContextCompat
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.example.musictidy.data.DuplicateGroup
import com.example.musictidy.data.MusicRepository
import com.example.musictidy.data.OrganizeChange
import com.example.musictidy.data.RenamePattern
import com.example.musictidy.data.TrackItem
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

enum class TidyTab {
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
    private val _uiState = MutableStateFlow(MainUiState())
    val uiState: StateFlow<MainUiState> = _uiState.asStateFlow()

    init {
        refreshPermissionState()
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
                        statusMessage = "Found ${tracks.size} audio files, ${plan.size} to rename/organize, ${duplicates.size} duplicate groups."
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
