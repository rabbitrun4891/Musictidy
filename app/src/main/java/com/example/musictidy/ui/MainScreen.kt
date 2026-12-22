package com.example.musictidy.ui

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Album
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.DriveFileMove
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.GridView
import androidx.compose.material.icons.filled.History
import androidx.compose.material.icons.filled.Lyrics
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.MusicNote
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.PlaylistAdd
import androidx.compose.material.icons.filled.QueueMusic
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Repeat
import androidx.compose.material.icons.filled.RepeatOne
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.SelectAll
import androidx.compose.material.icons.filled.Shuffle
import androidx.compose.material.icons.filled.SkipNext
import androidx.compose.material.icons.filled.SkipPrevious
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.media3.common.Player
import com.example.musictidy.data.LibraryCategory
import com.example.musictidy.data.RenamePattern
import com.example.musictidy.data.TrackGroup
import com.example.musictidy.data.Playlist
import com.example.musictidy.data.TrackItem
import com.example.musictidy.ui.theme.AccentAmber
import com.example.musictidy.ui.theme.AccentTeal
import com.example.musictidy.ui.theme.BadgeAlbums
import com.example.musictidy.ui.theme.BadgeAllSongs
import com.example.musictidy.ui.theme.BadgeArtists
import com.example.musictidy.ui.theme.BadgePlaylists
import com.example.musictidy.ui.theme.BadgeFolders
import com.example.musictidy.ui.theme.BadgeRecentAdded
import com.example.musictidy.ui.theme.BadgeRecentPlayed
import com.example.musictidy.ui.theme.BgBlack
import com.example.musictidy.ui.theme.SurfaceCard
import com.example.musictidy.ui.theme.SurfaceElevated
import com.example.musictidy.ui.theme.SurfaceMini

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun MainScreen(viewModel: MainViewModel) {
    val state by viewModel.uiState.collectAsState()
    val context = LocalContext.current
    var showDeleteConfirm by remember { mutableStateOf(false) }

    BackHandler {
        when {
            state.selectedTab == TidyTab.LIBRARY && state.libraryCategory != LibraryCategory.HOME ->
                viewModel.navigateLibraryBack()
            state.selectedTab != TidyTab.LIBRARY ->
                viewModel.onTabSelected(TidyTab.LIBRARY)
            else ->
                (context as? Activity)?.moveTaskToBack(true)
        }
    }

    val legacyPermLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions()
    ) {
        viewModel.refreshPermissionState()
    }

    state.editingTrack?.let { track ->
        EditTrackDialog(
            track = track,
            onDismiss = viewModel::dismissEditor,
            onSave = { baseName, folderName, title, artist, album, trackNum ->
                viewModel.saveTrackEdits(track, baseName, folderName, title, artist, album, trackNum)
            }
        )
    }

    state.renamingFolder?.let { group ->
        RenameFolderDialog(
            currentName = group.title,
            onDismiss = viewModel::dismissFolderRename,
            onSave = { newName -> viewModel.saveFolderRename(group, newName) }
        )
    }

    if (state.showCreatePlaylistDialog) {
        CreatePlaylistDialog(
            onDismiss = viewModel::dismissCreatePlaylistDialog,
            onCreate = viewModel::createPlaylist
        )
    }

    if (state.showAddToPlaylistDialog) {
        AddToPlaylistDialog(
            playlists = state.playlists,
            trackCount = state.pendingPlaylistPaths.size,
            onDismiss = viewModel::dismissAddToPlaylist,
            onPickExisting = viewModel::addPendingTracksToPlaylist,
            onCreateNew = viewModel::createPlaylistWithPendingTracks
        )
    }

    if (state.showBatchEditDialog) {
        BatchEditDialog(
            count = state.selectedPaths.size,
            onDismiss = viewModel::dismissBatchEditor,
            onApply = viewModel::applyBatchEdit
        )
    }

    if (showDeleteConfirm) {
        val count = state.duplicateGroups.sumOf { it.deletePaths.size }
        AlertDialog(
            onDismissRequest = { showDeleteConfirm = false },
            title = { Text("Delete $count duplicate files?") },
            text = { Text("One copy from each duplicate group will always be kept. This cannot be undone.") },
            confirmButton = {
                TextButton(
                    onClick = {
                        showDeleteConfirm = false
                        viewModel.deleteSelectedDuplicates()
                    }
                ) { Text("Delete", color = MaterialTheme.colorScheme.error) }
            },
            dismissButton = {
                TextButton(onClick = { showDeleteConfirm = false }) { Text("Cancel") }
            }
        )
    }

    Scaffold(
        containerColor = BgBlack,
        bottomBar = {
            if (state.hasFullAccess) {
                Column(modifier = Modifier.background(BgBlack)) {
                    if (state.selectedTab != TidyTab.PLAYER && state.currentTrack != null) {
                        FloatingMiniPlayer(
                            track = state.currentTrack!!,
                            artwork = state.currentArtwork,
                            isPlaying = state.isPlaying,
                            progress = if (state.durationMs > 0L) {
                                (state.positionMs.toFloat() / state.durationMs.toFloat()).coerceIn(0f, 1f)
                            } else 0f,
                            onTap = { viewModel.onTabSelected(TidyTab.PLAYER) },
                            onTogglePlay = viewModel::togglePlayPause
                        )
                    }
                    NavigationBar(containerColor = Color(0xFF0A0C10)) {
                        NavigationBarItem(
                            selected = state.selectedTab == TidyTab.LIBRARY,
                            onClick = { viewModel.onTabSelected(TidyTab.LIBRARY) },
                            icon = { Icon(Icons.Default.GridView, contentDescription = null) },
                            label = { Text("Library") }
                        )
                        NavigationBarItem(
                            selected = state.selectedTab == TidyTab.PLAYER,
                            onClick = { viewModel.onTabSelected(TidyTab.PLAYER) },
                            icon = { Icon(Icons.Default.Album, contentDescription = null) },
                            label = { Text("Player") }
                        )
                        NavigationBarItem(
                            selected = state.selectedTab == TidyTab.ORGANIZE,
                            onClick = { viewModel.onTabSelected(TidyTab.ORGANIZE) },
                            icon = { Icon(Icons.Default.DriveFileMove, contentDescription = null) },
                            label = { Text("Organize") }
                        )
                        NavigationBarItem(
                            selected = state.selectedTab == TidyTab.DUPLICATES,
                            onClick = { viewModel.onTabSelected(TidyTab.DUPLICATES) },
                            icon = { Icon(Icons.Default.ContentCopy, contentDescription = null) },
                            label = { Text("Dupes") }
                        )
                    }
                }
            }
        }
    ) { innerPadding ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
        ) {
            if (!state.hasFullAccess) {
                PermissionPrompt(
                    onGrantClick = {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                            context.startActivity(
                                Intent(
                                    Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                                    Uri.parse("package:${context.packageName}")
                                )
                            )
                        } else {
                            legacyPermLauncher.launch(
                                arrayOf(
                                    Manifest.permission.READ_EXTERNAL_STORAGE,
                                    Manifest.permission.WRITE_EXTERNAL_STORAGE
                                )
                            )
                        }
                    }
                )
                return@Box
            }

            when (state.selectedTab) {
                TidyTab.LIBRARY -> PowerampLibraryHost(
                    state = state,
                    loadThumbnail = { viewModel.loadThumbnail(it) },
                    onOpenCategory = viewModel::openCategory,
                    onOpenGroup = viewModel::openGroup,
                    onBack = { viewModel.navigateLibraryBack() },
                    onScan = viewModel::scanLibrary,
                    onAutoFetchLyrics = viewModel::autoFetchAllLyrics,
                    onSearchChanged = viewModel::onSearchQueryChanged,
                    onPlayTrack = { viewModel.playTrack(it, openPlayerTab = true) },
                    onEditTrack = viewModel::openEditor,
                    onRenameFolder = viewModel::openFolderRename,
                    onToggleSelect = viewModel::toggleTrackSelection,
                    onSelectAll = viewModel::selectAllTracks,
                    onClearSelection = viewModel::clearSelection,
                    onOpenBatchEdit = viewModel::openBatchEditor,
                    onBatchAutoTag = viewModel::autoUpdateSelectedFromLyrics,
                    onBatchAddToPlaylist = { viewModel.openAddToPlaylist(state.selectedPaths.toList()) },
                    onCreatePlaylist = viewModel::openCreatePlaylistDialog,
                    onDeletePlaylist = viewModel::deletePlaylist,
                    onRemoveFromPlaylist = viewModel::removeTrackFromCurrentPlaylist
                )

                TidyTab.PLAYER -> NowPlayingScreen(
                    state = state,
                    onTogglePlay = viewModel::togglePlayPause,
                    onSeek = viewModel::seekTo,
                    onNext = viewModel::skipNext,
                    onPrev = viewModel::skipPrevious,
                    onToggleShuffle = viewModel::toggleShuffle,
                    onCycleRepeat = viewModel::cycleRepeatMode,
                    onToggleLyrics = viewModel::toggleLyricsView,
                    onRefreshLyrics = { viewModel.loadLyricsForCurrent(forceRefresh = true) },
                    onEditTrack = { state.currentTrack?.let(viewModel::openEditor) },
                    onAutoTagFromLyrics = viewModel::autoUpdateCurrentFromLyrics,
                    onAddCurrentToPlaylist = { state.currentTrack?.let { viewModel.openAddToPlaylist(listOf(it.path)) } }
                )

                TidyTab.ORGANIZE -> OrganizeScreen(
                    state = state,
                    onPatternChanged = viewModel::onPatternChanged,
                    onToggleFolders = viewModel::onOrganizeFoldersToggled,
                    onToggleItem = viewModel::toggleOrganizeItem,
                    onApply = viewModel::applyOrganizeChanges
                )

                TidyTab.DUPLICATES -> DuplicatesScreen(
                    state = state,
                    onToggleSimilar = viewModel::onIncludeSimilarToggled,
                    onToggleDelete = viewModel::toggleDuplicateDelete,
                    onDeleteClick = { showDeleteConfirm = true }
                )
            }
        }
    }
}

@Composable
private fun PowerampLibraryHost(
    state: MainUiState,
    loadThumbnail: suspend (String) -> Bitmap?,
    onOpenCategory: (LibraryCategory) -> Unit,
    onOpenGroup: (TrackGroup) -> Unit,
    onBack: () -> Unit,
    onScan: () -> Unit,
    onAutoFetchLyrics: () -> Unit,
    onSearchChanged: (String) -> Unit,
    onPlayTrack: (TrackItem) -> Unit,
    onEditTrack: (TrackItem) -> Unit,
    onRenameFolder: (TrackGroup) -> Unit,
    onToggleSelect: (String) -> Unit,
    onSelectAll: (List<TrackItem>) -> Unit,
    onClearSelection: () -> Unit,
    onOpenBatchEdit: () -> Unit,
    onBatchAutoTag: () -> Unit,
    onBatchAddToPlaylist: () -> Unit,
    onCreatePlaylist: () -> Unit,
    onDeletePlaylist: (String) -> Unit,
    onRemoveFromPlaylist: (String) -> Unit
) {
    var menuExpanded by remember { mutableStateOf(false) }

    val headerTitle = when {
        state.selectedGroupTitle != null -> state.selectedGroupTitle
        else -> state.libraryCategory.label
    }

    Column(modifier = Modifier.fillMaxSize().background(BgBlack)) {
        // Poweramp-style large header with circular outlined ⋮ button
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 20.dp, vertical = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                if (state.libraryCategory != LibraryCategory.HOME) {
                    IconButton(onClick = onBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back", tint = MaterialTheme.colorScheme.onBackground)
                    }
                }
                Text(
                    text = headerTitle,
                    fontSize = 30.sp,
                    fontWeight = FontWeight.Light,
                    color = MaterialTheme.colorScheme.onBackground,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
            Box {
                Box(
                    modifier = Modifier
                        .size(42.dp)
                        .clip(CircleShape)
                        .border(1.5.dp, Color(0xFF9AA3B2), CircleShape)
                        .clickable { menuExpanded = true },
                    contentAlignment = Alignment.Center
                ) {
                    Icon(Icons.Default.MoreVert, contentDescription = "Menu", tint = MaterialTheme.colorScheme.onBackground)
                }
                DropdownMenu(expanded = menuExpanded, onDismissRequest = { menuExpanded = false }) {
                    DropdownMenuItem(
                        text = { Text("Rescan Music Library") },
                        onClick = { menuExpanded = false; onScan() }
                    )
                    DropdownMenuItem(
                        text = { Text("Auto-Save All Lyrics") },
                        onClick = { menuExpanded = false; onAutoFetchLyrics() }
                    )
                }
            }
        }

        state.statusMessage?.let {
            Text(
                text = it,
                modifier = Modifier.padding(horizontal = 20.dp, vertical = 4.dp),
                style = MaterialTheme.typography.labelMedium,
                color = AccentTeal
            )
        }
        state.errorMessage?.let {
            Text(
                text = it,
                modifier = Modifier.padding(horizontal = 20.dp, vertical = 4.dp),
                style = MaterialTheme.typography.labelMedium,
                color = MaterialTheme.colorScheme.error
            )
        }

        if (state.tracks.isEmpty() && !state.isScanning) {
            Box(modifier = Modifier.fillMaxSize().padding(24.dp), contentAlignment = Alignment.Center) {
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text("Your library is saved once scanned.", color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Button(onClick = onScan) { Text("Scan Music Files") }
                }
            }
            return@Column
        }

        when {
            state.libraryCategory == LibraryCategory.HOME -> {
                LazyColumn(
                    modifier = Modifier.fillMaxSize().padding(horizontal = 16.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    item {
                        CategoryRow("All Songs", state.tracks.size, Icons.Default.MusicNote, BadgeAllSongs) {
                            onOpenCategory(LibraryCategory.ALL_SONGS)
                        }
                    }
                    item {
                        val count = state.tracks.map { it.folderPath }.distinct().size
                        CategoryRow("Folders", count, Icons.Default.Folder, BadgeFolders) {
                            onOpenCategory(LibraryCategory.FOLDERS)
                        }
                    }
                    item {
                        val count = state.tracks.map { it.album }.distinct().size
                        CategoryRow("Albums", count, Icons.Default.Album, BadgeAlbums) {
                            onOpenCategory(LibraryCategory.ALBUMS)
                        }
                    }
                    item {
                        val count = state.tracks.map { it.artist }.distinct().size
                        CategoryRow("Artists", count, Icons.Default.Mic, BadgeArtists) {
                            onOpenCategory(LibraryCategory.ARTISTS)
                        }
                    }
                    item {
                        CategoryRow("Playlists", state.playlists.size, Icons.Default.QueueMusic, BadgePlaylists) {
                            onOpenCategory(LibraryCategory.PLAYLISTS)
                        }
                    }
                    item {
                        val count = state.tracks.count { it.lastPlayedMs > 0L }
                        CategoryRow("Recently Played", count, Icons.Default.History, BadgeRecentPlayed) {
                            onOpenCategory(LibraryCategory.RECENTLY_PLAYED)
                        }
                    }
                    item {
                        CategoryRow("Recently Added", state.tracks.size, Icons.Default.Add, BadgeRecentAdded) {
                            onOpenCategory(LibraryCategory.RECENTLY_ADDED)
                        }
                    }
                }
            }

            state.selectedGroupKey == null &&
                (state.libraryCategory == LibraryCategory.FOLDERS ||
                    state.libraryCategory == LibraryCategory.ALBUMS ||
                    state.libraryCategory == LibraryCategory.ARTISTS) -> {
                val groups = remember(state.tracks, state.libraryCategory) {
                    when (state.libraryCategory) {
                        LibraryCategory.FOLDERS -> state.tracks.groupBy { it.folderPath }.map { (folderPath, list) ->
                            TrackGroup(
                                key = folderPath,
                                title = list.first().folderName,
                                subtitle = "${list.size} songs • $folderPath",
                                representativeTrackPath = list.first().path,
                                tracks = list.sortedBy { it.name.lowercase() },
                                isFolder = true
                            )
                        }.sortedBy { it.title.lowercase() }

                        LibraryCategory.ALBUMS -> state.tracks.groupBy { it.album }.map { (album, list) ->
                            TrackGroup(
                                key = album,
                                title = album,
                                subtitle = "${list.first().artist} • ${list.size} songs",
                                representativeTrackPath = list.first().path,
                                tracks = list.sortedBy { it.trackNumber ?: 999 }
                            )
                        }.sortedBy { it.title.lowercase() }

                        LibraryCategory.ARTISTS -> state.tracks.groupBy { it.artist }.map { (artist, list) ->
                            val albumCount = list.map { it.album }.distinct().size
                            TrackGroup(
                                key = artist,
                                title = artist,
                                subtitle = "$albumCount albums • ${list.size} songs",
                                representativeTrackPath = list.first().path,
                                tracks = list.sortedBy { it.title.lowercase() }
                            )
                        }.sortedBy { it.title.lowercase() }

                        else -> emptyList()
                    }
                }

                LazyColumn(
                    modifier = Modifier.fillMaxSize().padding(horizontal = 16.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    items(groups, key = { it.key }) { group ->
                        GroupArtCard(
                            group = group,
                            loadThumbnail = loadThumbnail,
                            onClick = { onOpenGroup(group) },
                            onRenameFolder = if (group.isFolder) ({ onRenameFolder(group) }) else null
                        )
                    }
                }
            }

            state.selectedGroupKey == null && state.libraryCategory == LibraryCategory.PLAYLISTS -> {
                Column(modifier = Modifier.fillMaxSize().padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Button(onClick = onCreatePlaylist, modifier = Modifier.fillMaxWidth()) {
                        Icon(Icons.Default.Add, contentDescription = null, modifier = Modifier.size(18.dp))
                        Spacer(modifier = Modifier.width(8.dp))
                        Text("New Playlist")
                    }
                    if (state.playlists.isEmpty()) {
                        Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                            Text("No playlists yet. Tap New Playlist to create one.", color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    } else {
                        LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            items(state.playlists, key = { it.id }) { pl ->
                                val repPath = pl.trackPaths.firstOrNull() ?: ""
                                var art by remember(repPath) { mutableStateOf<Bitmap?>(null) }
                                LaunchedEffect(repPath) { if (repPath.isNotBlank()) art = loadThumbnail(repPath) }
                                Card(
                                    modifier = Modifier.fillMaxWidth().clickable {
                                        onOpenGroup(TrackGroup(key = pl.id, title = pl.name, subtitle = "${pl.trackPaths.size} songs", representativeTrackPath = repPath, tracks = emptyList()))
                                    },
                                    colors = CardDefaults.cardColors(containerColor = SurfaceCard)
                                ) {
                                    Row(modifier = Modifier.fillMaxWidth().padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
                                        ArtworkThumb(bitmap = art, sizeDp = 50, isFolder = false)
                                        Spacer(modifier = Modifier.width(12.dp))
                                        Column(modifier = Modifier.weight(1f)) {
                                            Text(pl.name, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                            Text("${pl.trackPaths.size} songs", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                        }
                                        IconButton(onClick = { onDeletePlaylist(pl.id) }) {
                                            Icon(Icons.Default.Delete, contentDescription = "Delete playlist", tint = MaterialTheme.colorScheme.onSurfaceVariant)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            else -> {
                val tracksToShow = remember(state.tracks, state.libraryCategory, state.selectedGroupKey) {
                    when {
                        state.selectedGroupKey != null && state.libraryCategory == LibraryCategory.FOLDERS ->
                            state.tracks.filter { it.folderPath == state.selectedGroupKey }.sortedBy { it.name.lowercase() }
                        state.selectedGroupKey != null && state.libraryCategory == LibraryCategory.ALBUMS ->
                            state.tracks.filter { it.album == state.selectedGroupKey }.sortedBy { it.trackNumber ?: 999 }
                        state.selectedGroupKey != null && state.libraryCategory == LibraryCategory.ARTISTS ->
                            state.tracks.filter { it.artist == state.selectedGroupKey }.sortedBy { it.title.lowercase() }
                        state.selectedGroupKey != null && state.libraryCategory == LibraryCategory.PLAYLISTS -> {
                            val pl = state.playlists.firstOrNull { it.id == state.selectedGroupKey }
                            val byPath = state.tracks.associateBy { it.path }
                            pl?.trackPaths?.mapNotNull { byPath[it] } ?: emptyList()
                        }
                        state.libraryCategory == LibraryCategory.RECENTLY_PLAYED ->
                            state.tracks.filter { it.lastPlayedMs > 0L }.sortedByDescending { it.lastPlayedMs }
                        state.libraryCategory == LibraryCategory.RECENTLY_ADDED ->
                            state.tracks.sortedByDescending { it.dateAddedMs }
                        else -> state.tracks
                    }
                }

                TrackListSection(
                    tracks = tracksToShow,
                    state = state,
                    loadThumbnail = loadThumbnail,
                    onSearchChanged = onSearchChanged,
                    onPlayTrack = onPlayTrack,
                    onEditTrack = onEditTrack,
                    onToggleSelect = onToggleSelect,
                    onSelectAll = onSelectAll,
                    onClearSelection = onClearSelection,
                    onOpenBatchEdit = onOpenBatchEdit,
                    onBatchAutoTag = onBatchAutoTag,
                    onBatchAddToPlaylist = onBatchAddToPlaylist,
                    isPlaylistView = state.libraryCategory == LibraryCategory.PLAYLISTS && state.selectedGroupKey != null,
                    onRemoveFromPlaylist = onRemoveFromPlaylist
                )
            }
        }
    }
}

@Composable
private fun CategoryRow(
    title: String,
    count: Int,
    icon: ImageVector,
    badgeColor: Color,
    onClick: () -> Unit
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable { onClick() }
            .padding(vertical = 10.dp, horizontal = 4.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(
            modifier = Modifier
                .size(44.dp)
                .clip(CircleShape)
                .background(badgeColor.copy(alpha = 0.85f)),
            contentAlignment = Alignment.Center
        ) {
            Icon(icon, contentDescription = null, tint = Color(0xFF0A0C10), modifier = Modifier.size(24.dp))
        }
        Spacer(modifier = Modifier.width(18.dp))
        Text(
            text = title,
            fontSize = 21.sp,
            fontWeight = FontWeight.Normal,
            color = MaterialTheme.colorScheme.onBackground,
            modifier = Modifier.weight(1f)
        )
        Text(
            text = count.toString(),
            style = MaterialTheme.typography.labelMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
    }
}

@Composable
private fun GroupArtCard(
    group: TrackGroup,
    loadThumbnail: suspend (String) -> Bitmap?,
    onClick: () -> Unit,
    onRenameFolder: (() -> Unit)?
) {
    var art by remember(group.representativeTrackPath) { mutableStateOf<Bitmap?>(null) }
    LaunchedEffect(group.representativeTrackPath) {
        art = loadThumbnail(group.representativeTrackPath)
    }

    Card(
        modifier = Modifier.fillMaxWidth().clickable { onClick() },
        colors = CardDefaults.cardColors(containerColor = SurfaceCard)
    ) {
        Row(
            modifier = Modifier.fillMaxWidth().padding(10.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            ArtworkThumb(bitmap = art, sizeDp = 52, isFolder = group.isFolder)
            Spacer(modifier = Modifier.width(12.dp))
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = group.title,
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                Text(
                    text = group.subtitle,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
            if (onRenameFolder != null) {
                IconButton(onClick = onRenameFolder) {
                    Icon(Icons.Default.Edit, contentDescription = "Rename folder", tint = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        }
    }
}

@Composable
private fun TrackListSection(
    tracks: List<TrackItem>,
    state: MainUiState,
    loadThumbnail: suspend (String) -> Bitmap?,
    onSearchChanged: (String) -> Unit,
    onPlayTrack: (TrackItem) -> Unit,
    onEditTrack: (TrackItem) -> Unit,
    onToggleSelect: (String) -> Unit,
    onSelectAll: (List<TrackItem>) -> Unit,
    onClearSelection: () -> Unit,
    onOpenBatchEdit: () -> Unit,
    onBatchAutoTag: () -> Unit,
    onBatchAddToPlaylist: () -> Unit,
    onCreatePlaylist: () -> Unit,
    onDeletePlaylist: (String) -> Unit,
    onRemoveFromPlaylist: (String) -> Unit
) {
    val filtered = remember(tracks, state.searchQuery) {
        val q = state.searchQuery.trim().lowercase()
        if (q.isEmpty()) tracks
        else tracks.filter {
            it.title.lowercase().contains(q) ||
                it.artist.lowercase().contains(q) ||
                it.album.lowercase().contains(q) ||
                it.name.lowercase().contains(q)
        }
    }
    val hasSelection = state.selectedPaths.isNotEmpty()

    Column(
        modifier = Modifier.fillMaxSize().padding(horizontal = 16.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        if (hasSelection) {
            Card(
                modifier = Modifier.fillMaxWidth(),
                colors = CardDefaults.cardColors(containerColor = SurfaceElevated)
            ) {
                Column(modifier = Modifier.padding(10.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text("${state.selectedPaths.size} selected", color = AccentTeal, fontWeight = FontWeight.Bold)
                        Row {
                            IconButton(onClick = { onSelectAll(filtered) }) {
                                Icon(Icons.Default.SelectAll, contentDescription = "Select all")
                            }
                            IconButton(onClick = onClearSelection) {
                                Icon(Icons.Default.Close, contentDescription = "Clear")
                            }
                        }
                    }
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Button(onClick = onOpenBatchEdit, modifier = Modifier.weight(1f), enabled = !state.isBusy) {
                            Icon(Icons.Default.Edit, contentDescription = null, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Batch Edit")
                        }
                        Button(onClick = onBatchAutoTag, modifier = Modifier.weight(1f), enabled = !state.isBusy) {
                            Icon(Icons.Default.AutoAwesome, contentDescription = null, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Auto-Tag")
                        }
                        Button(onClick = onBatchAddToPlaylist, modifier = Modifier.weight(1f), enabled = !state.isBusy) {
                            Icon(Icons.Default.PlaylistAdd, contentDescription = null, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("List")
                        }
                    }
                }
            }
        } else {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(
                    value = state.searchQuery,
                    onValueChange = onSearchChanged,
                    modifier = Modifier.weight(1f),
                    placeholder = { Text("Filter songs...") },
                    leadingIcon = { Icon(Icons.Default.Search, contentDescription = null) },
                    singleLine = true,
                    shape = RoundedCornerShape(14.dp)
                )
                if (filtered.isNotEmpty()) {
                    TextButton(onClick = { onSelectAll(filtered) }) { Text("Select") }
                }
            }
        }

        LazyColumn(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            items(filtered, key = { it.path }) { track ->
                val isCurrent = state.currentTrack?.path == track.path
                val isSelected = track.path in state.selectedPaths
                var art by remember(track.path) { mutableStateOf<Bitmap?>(null) }
                LaunchedEffect(track.path) { art = loadThumbnail(track.path) }

                Card(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable {
                            if (hasSelection) onToggleSelect(track.path) else onPlayTrack(track)
                        },
                    colors = CardDefaults.cardColors(
                        containerColor = if (isSelected || isCurrent) SurfaceElevated else SurfaceCard
                    )
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth().padding(horizontal = 6.dp, vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Checkbox(checked = isSelected, onCheckedChange = { onToggleSelect(track.path) })
                        ArtworkThumb(bitmap = art, sizeDp = 42, isFolder = false)
                        Spacer(modifier = Modifier.width(10.dp))
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = track.title,
                                style = MaterialTheme.typography.titleSmall,
                                fontWeight = FontWeight.SemiBold,
                                color = if (isCurrent) AccentTeal else MaterialTheme.colorScheme.onSurface,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                            Text(
                                text = "${track.artist} • ${track.album}",
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                        if (isPlaylistView) {
                            IconButton(onClick = { onRemoveFromPlaylist(track.path) }) {
                                Icon(Icons.Default.Close, contentDescription = "Remove from playlist", tint = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                        }
                        IconButton(onClick = { onEditTrack(track) }) {
                            Icon(Icons.Default.Edit, contentDescription = "Edit track", tint = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun ArtworkThumb(bitmap: Bitmap?, sizeDp: Int, isFolder: Boolean) {
    Surface(
        color = SurfaceElevated,
        shape = RoundedCornerShape(10.dp),
        modifier = Modifier.size(sizeDp.dp)
    ) {
        if (bitmap != null) {
            Image(
                bitmap = bitmap.asImageBitmap(),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize()
            )
        } else {
            Box(contentAlignment = Alignment.Center) {
                Icon(
                    imageVector = if (isFolder) Icons.Default.Folder else Icons.Default.MusicNote,
                    contentDescription = null,
                    tint = AccentTeal.copy(alpha = 0.7f),
                    modifier = Modifier.size((sizeDp / 2).dp)
                )
            }
        }
    }
}

@Composable
private fun FloatingMiniPlayer(
    track: TrackItem,
    artwork: Bitmap?,
    isPlaying: Boolean,
    progress: Float,
    onTap: () -> Unit,
    onTogglePlay: () -> Unit
) {
    Surface(
        color = SurfaceMini,
        shape = RoundedCornerShape(18.dp),
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 12.dp, vertical = 6.dp)
            .clickable { onTap() }
    ) {
        Column(modifier = Modifier.padding(horizontal = 12.dp, vertical = 10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                ArtworkThumb(bitmap = artwork, sizeDp = 42, isFolder = false)
                Spacer(modifier = Modifier.width(12.dp))
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = "\"${track.title}\" by ${track.artist}",
                        style = MaterialTheme.typography.bodyMedium,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                    Text(
                        text = track.album,
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
                IconButton(onClick = onTogglePlay) {
                    Icon(
                        imageVector = if (isPlaying) Icons.Default.Pause else Icons.Default.PlayArrow,
                        contentDescription = "Play or pause",
                        modifier = Modifier.size(30.dp)
                    )
                }
            }
            Spacer(modifier = Modifier.height(6.dp))
            LinearProgressIndicator(
                progress = { progress },
                modifier = Modifier.fillMaxWidth().height(4.dp).clip(CircleShape),
                color = Color(0xFF9AA3B2),
                trackColor = Color(0xFF2B2F3C)
            )
        }
    }
}

@Composable
private fun NowPlayingScreen(
    state: MainUiState,
    onTogglePlay: () -> Unit,
    onSeek: (Long) -> Unit,
    onNext: () -> Unit,
    onPrev: () -> Unit,
    onToggleShuffle: () -> Unit,
    onCycleRepeat: () -> Unit,
    onToggleLyrics: () -> Unit,
    onRefreshLyrics: () -> Unit,
    onEditTrack: () -> Unit,
    onAutoTagFromLyrics: () -> Unit,
    onAddCurrentToPlaylist: () -> Unit
) {
    val track = state.currentTrack
    val bgBrush = Brush.verticalGradient(colors = listOf(Color(0xFF151C24), BgBlack, BgBlack))

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(bgBrush)
            .padding(horizontal = 22.dp, vertical = 12.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = if (state.showLyricsView) "LYRICS" else "NOW PLAYING",
                style = MaterialTheme.typography.labelLarge,
                letterSpacing = 1.5.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
            Row {
                if (track != null) {
                    IconButton(onClick = onAddCurrentToPlaylist) {
                        Icon(Icons.Default.PlaylistAdd, contentDescription = "Add to playlist", tint = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    IconButton(onClick = onEditTrack) {
                        Icon(Icons.Default.Edit, contentDescription = "Edit track", tint = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    if (state.showLyricsView) {
                        if (state.currentLyrics?.hasMatchedTags == true) {
                            IconButton(onClick = onAutoTagFromLyrics) {
                                Icon(Icons.Default.AutoAwesome, contentDescription = "Auto-tag from lyrics", tint = AccentAmber)
                            }
                        }
                        IconButton(onClick = onRefreshLyrics) {
                            Icon(Icons.Default.Refresh, contentDescription = "Refresh lyrics", tint = AccentTeal)
                        }
                    }
                    IconButton(onClick = onToggleLyrics) {
                        Icon(
                            Icons.Default.Lyrics,
                            contentDescription = "Toggle lyrics",
                            tint = if (state.showLyricsView) AccentTeal else MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                }
            }
        }

        if (track == null) {
            Box(modifier = Modifier.weight(1f), contentAlignment = Alignment.Center) {
                Text("Open Library and tap a song to play.", color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            return
        }

        Spacer(modifier = Modifier.height(10.dp))

        Box(modifier = Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
            if (state.showLyricsView) {
                LyricsPanel(state = state, onSeek = onSeek)
            } else {
                Surface(
                    modifier = Modifier
                        .fillMaxWidth(0.92f)
                        .aspectRatio(1f)
                        .clip(RoundedCornerShape(22.dp))
                        .clickable { onToggleLyrics() },
                    color = SurfaceElevated
                ) {
                    if (state.currentArtwork != null) {
                        Image(
                            bitmap = state.currentArtwork.asImageBitmap(),
                            contentDescription = "Album art",
                            contentScale = ContentScale.Crop,
                            modifier = Modifier.fillMaxSize()
                        )
                    } else {
                        Box(contentAlignment = Alignment.Center) {
                            Icon(Icons.Default.MusicNote, contentDescription = null, modifier = Modifier.size(96.dp), tint = AccentTeal.copy(alpha = 0.6f))
                        }
                    }
                }
            }
        }

        Spacer(modifier = Modifier.height(16.dp))

        Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Column(modifier = Modifier.weight(1f)) {
                Text(track.title, style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text("${track.artist} • ${track.album}", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            Spacer(modifier = Modifier.width(8.dp))
            Surface(color = SurfaceElevated, shape = RoundedCornerShape(8.dp)) {
                Text(track.formatBadge, modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp), style = MaterialTheme.typography.labelSmall, color = AccentAmber, fontWeight = FontWeight.Bold)
            }
        }

        Spacer(modifier = Modifier.height(12.dp))
        val maxDur = state.durationMs.coerceAtLeast(1L).toFloat()
        Slider(
            value = state.positionMs.coerceIn(0L, maxDur.toLong()).toFloat(),
            onValueChange = { onSeek(it.toLong()) },
            valueRange = 0f..maxDur,
            colors = SliderDefaults.colors(thumbColor = AccentTeal, activeTrackColor = AccentTeal, inactiveTrackColor = SurfaceElevated)
        )
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text(formatTime(state.positionMs), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Text(formatTime(state.durationMs), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }

        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceEvenly, verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = onToggleShuffle) {
                Icon(Icons.Default.Shuffle, contentDescription = "Shuffle", tint = if (state.shuffleEnabled) AccentTeal else MaterialTheme.colorScheme.onSurfaceVariant)
            }
            IconButton(onClick = onPrev, modifier = Modifier.size(52.dp)) {
                Icon(Icons.Default.SkipPrevious, contentDescription = "Previous", modifier = Modifier.size(36.dp))
            }
            Surface(modifier = Modifier.size(72.dp).clip(CircleShape).clickable { onTogglePlay() }, color = AccentTeal, shape = CircleShape) {
                Box(contentAlignment = Alignment.Center) {
                    Icon(if (state.isPlaying) Icons.Default.Pause else Icons.Default.PlayArrow, contentDescription = "Play/Pause", tint = Color(0xFF04221E), modifier = Modifier.size(40.dp))
                }
            }
            IconButton(onClick = onNext, modifier = Modifier.size(52.dp)) {
                Icon(Icons.Default.SkipNext, contentDescription = "Next", modifier = Modifier.size(36.dp))
            }
            IconButton(onClick = onCycleRepeat) {
                Icon(
                    if (state.repeatMode == Player.REPEAT_MODE_ONE) Icons.Default.RepeatOne else Icons.Default.Repeat,
                    contentDescription = "Repeat",
                    tint = if (state.repeatMode != Player.REPEAT_MODE_OFF) AccentTeal else MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }
    }
}

@Composable
private fun LyricsPanel(state: MainUiState, onSeek: (Long) -> Unit) {
    val lyrics = state.currentLyrics
    if (state.isLoadingLyrics) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
            CircularProgressIndicator(color = AccentTeal)
            Text("Loading & autosaving lyrics...", color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        return
    }
    if (lyrics == null || !lyrics.hasAny) {
        Text(state.lyricsStatus ?: "No lyrics found.", color = MaterialTheme.colorScheme.onSurfaceVariant)
        return
    }
    if (lyrics.hasSynced) {
        val listState = rememberLazyListState()
        val activeIndex = remember(state.positionMs, lyrics.syncedLines) {
            lyrics.syncedLines.indexOfLast { it.timeMs <= state.positionMs }.coerceAtLeast(0)
        }
        LaunchedEffect(activeIndex) {
            listState.animateScrollToItem((activeIndex - 3).coerceAtLeast(0))
        }
        LazyColumn(
            state = listState,
            modifier = Modifier.fillMaxSize(),
            verticalArrangement = Arrangement.spacedBy(14.dp),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            item { Text("Auto-saved • ${lyrics.source}", style = MaterialTheme.typography.labelSmall, color = AccentAmber) }
            itemsIndexed(lyrics.syncedLines) { index, line ->
                val isActive = index == activeIndex
                Text(
                    text = line.text,
                    modifier = Modifier.fillMaxWidth().clickable { onSeek(line.timeMs) }.padding(horizontal = 8.dp, vertical = 2.dp),
                    textAlign = TextAlign.Center,
                    style = if (isActive) MaterialTheme.typography.titleLarge else MaterialTheme.typography.bodyLarge,
                    fontWeight = if (isActive) FontWeight.Bold else FontWeight.Normal,
                    color = if (isActive) AccentTeal else MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.65f)
                )
            }
        }
    } else {
        LazyColumn(modifier = Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            item { Text("Auto-saved plain lyrics • ${lyrics.source}", style = MaterialTheme.typography.labelSmall, color = AccentAmber) }
            item { Text(lyrics.plainText.orEmpty(), style = MaterialTheme.typography.bodyLarge, lineHeight = 26.sp) }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun OrganizeScreen(
    state: MainUiState,
    onPatternChanged: (RenamePattern) -> Unit,
    onToggleFolders: (Boolean) -> Unit,
    onToggleItem: (String) -> Unit,
    onApply: () -> Unit
) {
    val selectedCount = state.organizePlan.count { it.selected }
    Column(modifier = Modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("Organize", fontSize = 28.sp, fontWeight = FontWeight.Light)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            RenamePattern.entries.forEach { pattern ->
                FilterChip(selected = state.renamePattern == pattern, onClick = { onPatternChanged(pattern) }, label = { Text(pattern.label) })
            }
        }
        Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
            Text("Sort into Music/Artist/Album folders", style = MaterialTheme.typography.bodyMedium)
            Switch(checked = state.organizeIntoFolders, onCheckedChange = onToggleFolders)
        }
        Button(onClick = onApply, modifier = Modifier.fillMaxWidth(), enabled = selectedCount > 0 && !state.isBusy) {
            Icon(Icons.Default.DriveFileMove, contentDescription = null, modifier = Modifier.size(18.dp))
            Spacer(modifier = Modifier.width(8.dp))
            Text("Apply ($selectedCount files)")
        }
        LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(state.organizePlan, key = { it.track.path }) { change ->
                Card(modifier = Modifier.fillMaxWidth(), colors = CardDefaults.cardColors(containerColor = SurfaceCard)) {
                    Row(modifier = Modifier.padding(8.dp), verticalAlignment = Alignment.CenterVertically) {
                        Checkbox(checked = change.selected, onCheckedChange = { onToggleItem(change.track.path) })
                        Column(modifier = Modifier.weight(1f)) {
                            Text(change.track.name, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text("→ ${change.targetName}", style = MaterialTheme.typography.titleSmall, color = AccentTeal, maxLines = 2, overflow = TextOverflow.Ellipsis)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun DuplicatesScreen(
    state: MainUiState,
    onToggleSimilar: (Boolean) -> Unit,
    onToggleDelete: (String, String) -> Unit,
    onDeleteClick: () -> Unit
) {
    val deleteCount = state.duplicateGroups.sumOf { it.deletePaths.size }
    Column(modifier = Modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("Duplicates", fontSize = 28.sp, fontWeight = FontWeight.Light)
        Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
            Text("Also match same Artist + Title", style = MaterialTheme.typography.bodyMedium)
            Switch(checked = state.includeSimilarDuplicates, onCheckedChange = onToggleSimilar)
        }
        Button(onClick = onDeleteClick, modifier = Modifier.fillMaxWidth(), enabled = deleteCount > 0 && !state.isBusy) {
            Icon(Icons.Default.Delete, contentDescription = null, modifier = Modifier.size(18.dp))
            Spacer(modifier = Modifier.width(8.dp))
            Text("Delete Selected ($deleteCount)")
        }
        LazyColumn(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            items(state.duplicateGroups, key = { it.id }) { group ->
                Card(modifier = Modifier.fillMaxWidth(), colors = CardDefaults.cardColors(containerColor = SurfaceCard)) {
                    Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(group.reason, style = MaterialTheme.typography.labelMedium, color = AccentAmber)
                        group.tracks.forEach { track ->
                            val isKeep = track.path == group.keepPath
                            Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                                Checkbox(checked = !isKeep && track.path in group.deletePaths, onCheckedChange = { onToggleDelete(group.id, track.path) }, enabled = !isKeep)
                                Column(modifier = Modifier.weight(1f)) {
                                    Text((if (isKeep) "[KEEP] " else "") + track.name, style = MaterialTheme.typography.bodySmall, color = if (isKeep) AccentTeal else MaterialTheme.colorScheme.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    Text("${formatSize(track.sizeBytes)} • ${track.path}", style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun EditTrackDialog(
    track: TrackItem,
    onDismiss: () -> Unit,
    onSave: (String, String, String, String, String, String) -> Unit
) {
    var fileName by remember(track.path) { mutableStateOf(track.file.nameWithoutExtension) }
    var folderName by remember(track.path) { mutableStateOf(track.folderName) }
    var title by remember(track.path) { mutableStateOf(track.title) }
    var artist by remember(track.path) { mutableStateOf(track.artist) }
    var album by remember(track.path) { mutableStateOf(track.album) }
    var trackNum by remember(track.path) { mutableStateOf(track.trackNumber?.toString() ?: "") }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Edit Track") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                OutlinedTextField(value = title, onValueChange = { title = it }, label = { Text("Song Title") }, singleLine = true)
                OutlinedTextField(value = artist, onValueChange = { artist = it }, label = { Text("Artist") }, singleLine = true)
                OutlinedTextField(value = album, onValueChange = { album = it }, label = { Text("Album") }, singleLine = true)
                OutlinedTextField(value = folderName, onValueChange = { folderName = it }, label = { Text("Folder Name") }, singleLine = true)
                OutlinedTextField(value = fileName, onValueChange = { fileName = it }, label = { Text("File Name (.${track.extension})") }, singleLine = true)
                OutlinedTextField(value = trackNum, onValueChange = { trackNum = it }, label = { Text("Track # (optional)") }, singleLine = true)
            }
        },
        confirmButton = {
            TextButton(onClick = { onSave(fileName, folderName, title, artist, album, trackNum) }) {
                Text("Save", color = AccentTeal)
            }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } }
    )
}

@Composable
private fun RenameFolderDialog(
    currentName: String,
    onDismiss: () -> Unit,
    onSave: (String) -> Unit
) {
    var name by remember(currentName) { mutableStateOf(currentName) }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Rename Folder") },
        text = {
            OutlinedTextField(value = name, onValueChange = { name = it }, label = { Text("Folder Name") }, singleLine = true)
        },
        confirmButton = {
            TextButton(onClick = { onSave(name) }) { Text("Rename", color = AccentTeal) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } }
    )
}

@Composable
private fun BatchEditDialog(
    count: Int,
    onDismiss: () -> Unit,
    onApply: (String, String, String, String, String) -> Unit
) {
    var title by remember { mutableStateOf("") }
    var artist by remember { mutableStateOf("") }
    var album by remember { mutableStateOf("") }
    var folderName by remember { mutableStateOf("") }
    var removeWords by remember { mutableStateOf("") }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Batch Edit ($count tracks)") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("Leave any field blank to keep existing values.", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                OutlinedTextField(value = title, onValueChange = { title = it }, label = { Text("Set Title (optional)") }, singleLine = true)
                OutlinedTextField(value = artist, onValueChange = { artist = it }, label = { Text("Set Artist (optional)") }, singleLine = true)
                OutlinedTextField(value = album, onValueChange = { album = it }, label = { Text("Set Album (optional)") }, singleLine = true)
                OutlinedTextField(value = folderName, onValueChange = { folderName = it }, label = { Text("Move to Folder Name (optional)") }, singleLine = true)
                OutlinedTextField(
                    value = removeWords,
                    onValueChange = { removeWords = it },
                    label = { Text("Remove words (comma-separated)") },
                    placeholder = { Text("Official Video, (HQ), Lyrics") },
                    singleLine = true
                )
            }
        },
        confirmButton = {
            TextButton(onClick = { onApply(title, artist, album, folderName, removeWords) }) {
                Text("Apply", color = AccentTeal)
            }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } }
    )
}

@Composable
private fun CreatePlaylistDialog(
    onDismiss: () -> Unit,
    onCreate: (String) -> Unit
) {
    var name by remember { mutableStateOf("") }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("New Playlist") },
        text = {
            OutlinedTextField(value = name, onValueChange = { name = it }, label = { Text("Playlist Name") }, singleLine = true)
        },
        confirmButton = {
            TextButton(onClick = { onCreate(name) }) { Text("Create", color = AccentTeal) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } }
    )
}

@Composable
private fun AddToPlaylistDialog(
    playlists: List<Playlist>,
    trackCount: Int,
    onDismiss: () -> Unit,
    onPickExisting: (String) -> Unit,
    onCreateNew: (String) -> Unit
) {
    var newName by remember { mutableStateOf("") }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Add $trackCount track(s) to Playlist") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                playlists.forEach { pl ->
                    Card(
                        modifier = Modifier.fillMaxWidth().clickable { onPickExisting(pl.id) },
                        colors = CardDefaults.cardColors(containerColor = SurfaceElevated)
                    ) {
                        Text(
                            text = "${pl.name} (${pl.trackPaths.size})",
                            modifier = Modifier.padding(12.dp),
                            style = MaterialTheme.typography.bodyMedium
                        )
                    }
                }
                OutlinedTextField(
                    value = newName,
                    onValueChange = { newName = it },
                    label = { Text("Or create new playlist") },
                    singleLine = true
                )
            }
        },
        confirmButton = {
            TextButton(
                onClick = { if (newName.isNotBlank()) onCreateNew(newName) else onDismiss() }
            ) { Text(if (newName.isNotBlank()) "Create & Add" else "Done", color = AccentTeal) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } }
    )
}

@Composable
private fun PermissionPrompt(onGrantClick: () -> Unit) {
    Column(
        modifier = Modifier.fillMaxSize().padding(24.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp, Alignment.CenterVertically),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Icon(Icons.Default.MusicNote, contentDescription = null, modifier = Modifier.size(64.dp), tint = AccentTeal)
        Text("File Access Needed", style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
        Text(
            "Grant file access so MusicTidy can organize, rename, play, and clean up your music library.",
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.Center
        )
        Button(onClick = onGrantClick) { Text("Grant File Access") }
    }
}

private fun formatSize(bytes: Long): String {
    val mb = bytes / (1024.0 * 1024.0)
    return if (mb >= 1.0) String.format("%.1f MB", mb) else "${bytes / 1024} KB"
}

private fun formatTime(ms: Long): String {
    val totalSec = (ms / 1000L).coerceAtLeast(0L)
    return String.format("%d:%02d", totalSec / 60L, totalSec % 60L)
}
