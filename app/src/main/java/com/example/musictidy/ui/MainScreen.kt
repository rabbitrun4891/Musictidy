package com.example.musictidy.ui

import android.Manifest
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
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
import androidx.compose.material.icons.filled.Album
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.SelectAll
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.DriveFileMove
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.LibraryMusic
import androidx.compose.material.icons.filled.Lyrics
import androidx.compose.material.icons.filled.MusicNote
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Repeat
import androidx.compose.material.icons.filled.RepeatOne
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Shuffle
import androidx.compose.material.icons.filled.SkipNext
import androidx.compose.material.icons.filled.SkipPrevious
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CircularProgressIndicator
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
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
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
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.media3.common.Player
import com.example.musictidy.data.RenamePattern
import com.example.musictidy.data.TrackItem
import com.example.musictidy.ui.theme.AccentAmber
import com.example.musictidy.ui.theme.AccentTeal
import com.example.musictidy.ui.theme.BgObsidian
import com.example.musictidy.ui.theme.SurfaceCharcoal
import com.example.musictidy.ui.theme.SurfaceElevated

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun MainScreen(viewModel: MainViewModel) {
    val state by viewModel.uiState.collectAsState()
    val context = LocalContext.current
    var showDeleteConfirm by remember { mutableStateOf(false) }

    val legacyPermLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions()
    ) {
        viewModel.refreshPermissionState()
    }

    state.editingTrack?.let { track ->
        EditTrackDialog(
            track = track,
            onDismiss = { viewModel.dismissEditor() },
            onSave = { baseName, title, artist, album, trackNum ->
                viewModel.saveTrackEdits(track, baseName, title, artist, album, trackNum)
            }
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
        containerColor = BgObsidian,
        topBar = {
            if (state.selectedTab != TidyTab.PLAYER) {
                TopAppBar(
                    colors = TopAppBarDefaults.topAppBarColors(
                        containerColor = BgObsidian,
                        titleContentColor = MaterialTheme.colorScheme.onBackground
                    ),
                    title = {
                        Text(
                            text = when (state.selectedTab) {
                                TidyTab.LIBRARY -> "MusicTidy"
                                TidyTab.ORGANIZE -> "Organize"
                                TidyTab.DUPLICATES -> "Duplicates"
                                TidyTab.PLAYER -> "Now Playing"
                            },
                            fontWeight = FontWeight.Bold
                        )
                    },
                    actions = {
                        if (state.hasFullAccess) {
                            IconButton(
                                onClick = { viewModel.scanLibrary() },
                                enabled = !state.isScanning && !state.isBusy
                            ) {
                                Icon(Icons.Default.Refresh, contentDescription = "Rescan library")
                            }
                        }
                    }
                )
            }
        },
        bottomBar = {
            if (state.hasFullAccess) {
                Column {
                    // Persistent Poweramp-style mini-player bar (except when already on Player tab)
                    if (state.selectedTab != TidyTab.PLAYER && state.currentTrack != null) {
                        MiniPlayerBar(
                            track = state.currentTrack!!,
                            isPlaying = state.isPlaying,
                            progress = if (state.durationMs > 0L) {
                                (state.positionMs.toFloat() / state.durationMs.toFloat()).coerceIn(0f, 1f)
                            } else 0f,
                            onTap = { viewModel.onTabSelected(TidyTab.PLAYER) },
                            onTogglePlay = { viewModel.togglePlayPause() },
                            onNext = { viewModel.skipNext() }
                        )
                    }
                    NavigationBar(containerColor = SurfaceCharcoal) {
                        NavigationBarItem(
                            selected = state.selectedTab == TidyTab.PLAYER,
                            onClick = { viewModel.onTabSelected(TidyTab.PLAYER) },
                            icon = { Icon(Icons.Default.Album, contentDescription = null) },
                            label = { Text("Player") }
                        )
                        NavigationBarItem(
                            selected = state.selectedTab == TidyTab.LIBRARY,
                            onClick = { viewModel.onTabSelected(TidyTab.LIBRARY) },
                            icon = { Icon(Icons.Default.LibraryMusic, contentDescription = null) },
                            label = { Text("Library") }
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
                            val intent = Intent(
                                Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                                Uri.parse("package:${context.packageName}")
                            )
                            context.startActivity(intent)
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
                    onAutoTagFromLyrics = viewModel::autoUpdateCurrentFromLyrics
                )

                TidyTab.LIBRARY -> LibraryScreen(
                    state = state,
                    onScan = viewModel::scanLibrary,
                    onSearchChanged = viewModel::onSearchQueryChanged,
                    onPlayTrack = { viewModel.playTrack(it, openPlayerTab = true) },
                    onEditTrack = viewModel::openEditor,
                    onToggleSelect = viewModel::toggleTrackSelection,
                    onSelectAll = viewModel::selectAllTracks,
                    onClearSelection = viewModel::clearSelection,
                    onOpenBatchEdit = viewModel::openBatchEditor,
                    onBatchAutoTag = viewModel::autoUpdateSelectedFromLyrics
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
    onAutoTagFromLyrics: () -> Unit
) {
    val track = state.currentTrack
    val bgBrush = Brush.verticalGradient(
        colors = listOf(Color(0xFF1A252C), BgObsidian, BgObsidian)
    )

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(bgBrush)
            .padding(horizontal = 22.dp, vertical = 12.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        // Top control strip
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
                    IconButton(onClick = onEditTrack) {
                        Icon(Icons.Default.Edit, contentDescription = "Edit track", tint = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    if (state.showLyricsView) {
                        if (state.currentLyrics?.hasMatchedTags == true) {
                            IconButton(onClick = onAutoTagFromLyrics) {
                                Icon(Icons.Default.AutoAwesome, contentDescription = "Auto-update tags from lyrics", tint = AccentAmber)
                            }
                        }
                        IconButton(onClick = onRefreshLyrics) {
                            Icon(Icons.Default.Refresh, contentDescription = "Refresh lyrics", tint = AccentTeal)
                        }
                    }
                    IconButton(onClick = onToggleLyrics) {
                        Icon(
                            imageVector = Icons.Default.Lyrics,
                            contentDescription = "Toggle lyrics",
                            tint = if (state.showLyricsView) AccentTeal else MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                }
            }
        }

        if (track == null) {
            Box(modifier = Modifier.weight(1f), contentAlignment = Alignment.Center) {
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Icon(
                        Icons.Default.Album,
                        contentDescription = null,
                        modifier = Modifier.size(96.dp),
                        tint = SurfaceElevated
                    )
                    Text(
                        "Scan your Library and tap a track to play",
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        textAlign = TextAlign.Center
                    )
                }
            }
            return
        }

        Spacer(modifier = Modifier.height(10.dp))

        // Main center stage: Album Art OR Synced Lyrics
        Box(
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth(),
            contentAlignment = Alignment.Center
        ) {
            if (state.showLyricsView) {
                LyricsPanel(
                    state = state,
                    onSeek = onSeek
                )
            } else {
                Surface(
                    modifier = Modifier
                        .fillMaxWidth(0.92f)
                        .aspectRatio(1f)
                        .clip(RoundedCornerShape(22.dp))
                        .clickable { onToggleLyrics() },
                    color = SurfaceElevated,
                    tonalElevation = 8.dp
                ) {
                    if (state.currentArtwork != null) {
                        Image(
                            bitmap = state.currentArtwork.asImageBitmap(),
                            contentDescription = "Album artwork",
                            contentScale = ContentScale.Crop,
                            modifier = Modifier.fillMaxSize()
                        )
                    } else {
                        Box(contentAlignment = Alignment.Center, modifier = Modifier.fillMaxSize()) {
                            Icon(
                                Icons.Default.MusicNote,
                                contentDescription = null,
                                modifier = Modifier.size(96.dp),
                                tint = AccentTeal.copy(alpha = 0.6f)
                            )
                        }
                    }
                }
            }
        }

        Spacer(modifier = Modifier.height(18.dp))

        // Track Title + Artist + Format Badge
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = track.title,
                    style = MaterialTheme.typography.headlineSmall,
                    fontWeight = FontWeight.Bold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                Text(
                    text = "${track.artist} • ${track.album}",
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
            Spacer(modifier = Modifier.width(10.dp))
            Surface(
                color = SurfaceElevated,
                shape = RoundedCornerShape(8.dp)
            ) {
                Text(
                    text = track.formatBadge,
                    modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
                    style = MaterialTheme.typography.labelSmall,
                    color = AccentAmber,
                    fontWeight = FontWeight.Bold
                )
            }
        }

        Spacer(modifier = Modifier.height(14.dp))

        // Seekbar
        val maxDur = state.durationMs.coerceAtLeast(1L).toFloat()
        Slider(
            value = state.positionMs.coerceIn(0L, maxDur.toLong()).toFloat(),
            onValueChange = { onSeek(it.toLong()) },
            valueRange = 0f..maxDur,
            colors = SliderDefaults.colors(
                thumbColor = AccentTeal,
                activeTrackColor = AccentTeal,
                inactiveTrackColor = SurfaceElevated
            )
        )
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            Text(formatTime(state.positionMs), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Text(formatTime(state.durationMs), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }

        Spacer(modifier = Modifier.height(8.dp))

        // Poweramp-style transport buttons
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceEvenly,
            verticalAlignment = Alignment.CenterVertically
        ) {
            IconButton(onClick = onToggleShuffle) {
                Icon(
                    Icons.Default.Shuffle,
                    contentDescription = "Shuffle",
                    tint = if (state.shuffleEnabled) AccentTeal else MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
            IconButton(onClick = onPrev, modifier = Modifier.size(52.dp)) {
                Icon(Icons.Default.SkipPrevious, contentDescription = "Previous", modifier = Modifier.size(36.dp))
            }
            Surface(
                modifier = Modifier
                    .size(72.dp)
                    .clip(CircleShape)
                    .clickable { onTogglePlay() },
                color = AccentTeal,
                shape = CircleShape
            ) {
                Box(contentAlignment = Alignment.Center) {
                    Icon(
                        imageVector = if (state.isPlaying) Icons.Default.Pause else Icons.Default.PlayArrow,
                        contentDescription = if (state.isPlaying) "Pause" else "Play",
                        tint = Color(0xFF04221E),
                        modifier = Modifier.size(40.dp)
                    )
                }
            }
            IconButton(onClick = onNext, modifier = Modifier.size(52.dp)) {
                Icon(Icons.Default.SkipNext, contentDescription = "Next", modifier = Modifier.size(36.dp))
            }
            IconButton(onClick = onCycleRepeat) {
                Icon(
                    imageVector = if (state.repeatMode == Player.REPEAT_MODE_ONE) Icons.Default.RepeatOne else Icons.Default.Repeat,
                    contentDescription = "Repeat",
                    tint = if (state.repeatMode != Player.REPEAT_MODE_OFF) AccentTeal else MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }
        Spacer(modifier = Modifier.height(8.dp))
    }
}

@Composable
private fun LyricsPanel(
    state: MainUiState,
    onSeek: (Long) -> Unit
) {
    val lyrics = state.currentLyrics
    if (state.isLoadingLyrics) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
            CircularProgressIndicator(color = AccentTeal)
            Text("Fetching lyrics from LRCLIB...", color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        return
    }
    if (lyrics == null || !lyrics.hasAny) {
        Text(
            text = state.lyricsStatus ?: "No lyrics loaded yet.",
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.Center
        )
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
            item {
                Text(
                    text = "Synced • ${lyrics.source}",
                    style = MaterialTheme.typography.labelSmall,
                    color = AccentAmber
                )
            }
            itemsIndexed(lyrics.syncedLines) { index, line ->
                val isActive = index == activeIndex
                Text(
                    text = line.text,
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { onSeek(line.timeMs) }
                        .padding(horizontal = 8.dp, vertical = 2.dp),
                    textAlign = TextAlign.Center,
                    style = if (isActive) MaterialTheme.typography.titleLarge else MaterialTheme.typography.bodyLarge,
                    fontWeight = if (isActive) FontWeight.Bold else FontWeight.Normal,
                    color = if (isActive) AccentTeal else MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.65f)
                )
            }
        }
    } else {
        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            item {
                Text(
                    text = "Plain lyrics • ${lyrics.source}",
                    style = MaterialTheme.typography.labelSmall,
                    color = AccentAmber
                )
            }
            item {
                Text(
                    text = lyrics.plainText.orEmpty(),
                    style = MaterialTheme.typography.bodyLarge,
                    color = MaterialTheme.colorScheme.onBackground,
                    lineHeight = 26.sp
                )
            }
        }
    }
}

@Composable
private fun MiniPlayerBar(
    track: TrackItem,
    isPlaying: Boolean,
    progress: Float,
    onTap: () -> Unit,
    onTogglePlay: () -> Unit,
    onNext: () -> Unit
) {
    Surface(
        color = SurfaceElevated,
        modifier = Modifier
            .fillMaxWidth()
            .clickable { onTap() }
    ) {
        Column {
            LinearProgressIndicator(
                progress = { progress },
                modifier = Modifier
                    .fillMaxWidth()
                    .height(2.dp),
                color = AccentTeal,
                trackColor = SurfaceCharcoal
            )
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 14.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Surface(
                    color = SurfaceCharcoal,
                    shape = RoundedCornerShape(8.dp),
                    modifier = Modifier.size(40.dp)
                ) {
                    Box(contentAlignment = Alignment.Center) {
                        Icon(Icons.Default.MusicNote, contentDescription = null, tint = AccentTeal, modifier = Modifier.size(20.dp))
                    }
                }
                Spacer(modifier = Modifier.width(12.dp))
                Column(modifier = Modifier.weight(1f)) {
                    Text(track.title, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(track.artist, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                IconButton(onClick = onTogglePlay) {
                    Icon(if (isPlaying) Icons.Default.Pause else Icons.Default.PlayArrow, contentDescription = "Play or pause")
                }
                IconButton(onClick = onNext) {
                    Icon(Icons.Default.SkipNext, contentDescription = "Next")
                }
            }
        }
    }
}

@Composable
private fun LibraryScreen(
    state: MainUiState,
    onScan: () -> Unit,
    onSearchChanged: (String) -> Unit,
    onPlayTrack: (TrackItem) -> Unit,
    onEditTrack: (TrackItem) -> Unit,
    onToggleSelect: (String) -> Unit,
    onSelectAll: (List<TrackItem>) -> Unit,
    onClearSelection: () -> Unit,
    onOpenBatchEdit: () -> Unit,
    onBatchAutoTag: () -> Unit
) {
    val filtered = remember(state.tracks, state.searchQuery) {
        val q = state.searchQuery.trim().lowercase()
        if (q.isEmpty()) state.tracks
        else state.tracks.filter {
            it.title.lowercase().contains(q) ||
                it.artist.lowercase().contains(q) ||
                it.album.lowercase().contains(q) ||
                it.name.lowercase().contains(q)
        }
    }
    val hasSelection = state.selectedPaths.isNotEmpty()

    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = 16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        state.statusMessage?.let {
            Text(it, style = MaterialTheme.typography.labelMedium, color = AccentTeal)
        }
        state.errorMessage?.let {
            Text(it, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.error)
        }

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
                        Text(
                            "${state.selectedPaths.size} selected",
                            style = MaterialTheme.typography.titleSmall,
                            color = AccentTeal,
                            fontWeight = FontWeight.Bold
                        )
                        Row {
                            IconButton(onClick = { onSelectAll(filtered) }) {
                                Icon(Icons.Default.SelectAll, contentDescription = "Select all")
                            }
                            IconButton(onClick = onClearSelection) {
                                Icon(Icons.Default.Close, contentDescription = "Clear selection")
                            }
                        }
                    }
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Button(
                            onClick = onOpenBatchEdit,
                            modifier = Modifier.weight(1f),
                            enabled = !state.isBusy
                        ) {
                            Icon(Icons.Default.Edit, contentDescription = null, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Batch Edit")
                        }
                        Button(
                            onClick = onBatchAutoTag,
                            modifier = Modifier.weight(1f),
                            enabled = !state.isBusy
                        ) {
                            Icon(Icons.Default.AutoAwesome, contentDescription = null, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("Auto-Tag")
                        }
                    }
                }
            }
        } else {
            OutlinedTextField(
                value = state.searchQuery,
                onValueChange = onSearchChanged,
                modifier = Modifier.fillMaxWidth(),
                placeholder = { Text("Search title, artist, album...") },
                leadingIcon = { Icon(Icons.Default.Search, contentDescription = null) },
                singleLine = true,
                shape = RoundedCornerShape(14.dp)
            )

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Button(
                    onClick = onScan,
                    modifier = Modifier.weight(1f),
                    enabled = !state.isScanning && !state.isBusy
                ) {
                    if (state.isScanning) {
                        CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp, color = Color(0xFF04221E))
                        Spacer(modifier = Modifier.size(8.dp))
                        Text("Scanning (${state.scannedCount})...")
                    } else {
                        Text(if (state.tracks.isEmpty()) "Scan Music Files" else "Rescan (${state.tracks.size})")
                    }
                }
                if (filtered.isNotEmpty()) {
                    TextButton(onClick = { onSelectAll(filtered) }) {
                        Text("Select")
                    }
                }
            }
        }

        LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(filtered, key = { it.path }) { track ->
                val isCurrent = state.currentTrack?.path == track.path
                val isSelected = track.path in state.selectedPaths
                Card(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable {
                            if (hasSelection) onToggleSelect(track.path) else onPlayTrack(track)
                        },
                    colors = CardDefaults.cardColors(
                        containerColor = if (isSelected || isCurrent) SurfaceElevated else SurfaceCharcoal
                    )
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 8.dp, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Checkbox(
                            checked = isSelected,
                            onCheckedChange = { onToggleSelect(track.path) }
                        )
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
                            Text(
                                text = "${track.formatBadge} • ${formatSize(track.sizeBytes)} • ${track.name}",
                                style = MaterialTheme.typography.labelSmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.75f),
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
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
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = 16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        FlowRow(
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            RenamePattern.entries.forEach { pattern ->
                FilterChip(
                    selected = state.renamePattern == pattern,
                    onClick = { onPatternChanged(pattern) },
                    label = { Text(pattern.label) }
                )
            }
        }

        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            Text("Sort into Music/Artist/Album folders", style = MaterialTheme.typography.bodyMedium)
            Switch(checked = state.organizeIntoFolders, onCheckedChange = onToggleFolders)
        }

        Button(
            onClick = onApply,
            modifier = Modifier.fillMaxWidth(),
            enabled = selectedCount > 0 && !state.isBusy
        ) {
            Icon(Icons.Default.DriveFileMove, contentDescription = null, modifier = Modifier.size(18.dp))
            Spacer(modifier = Modifier.size(8.dp))
            Text("Apply ($selectedCount files)")
        }

        LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(state.organizePlan, key = { it.track.path }) { change ->
                Card(
                    modifier = Modifier.fillMaxWidth(),
                    colors = CardDefaults.cardColors(containerColor = SurfaceCharcoal)
                ) {
                    Row(
                        modifier = Modifier.padding(8.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Checkbox(
                            checked = change.selected,
                            onCheckedChange = { onToggleItem(change.track.path) }
                        )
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
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = 16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            Text("Also match same Artist + Title", style = MaterialTheme.typography.bodyMedium)
            Switch(checked = state.includeSimilarDuplicates, onCheckedChange = onToggleSimilar)
        }

        Button(
            onClick = onDeleteClick,
            modifier = Modifier.fillMaxWidth(),
            enabled = deleteCount > 0 && !state.isBusy
        ) {
            Icon(Icons.Default.Delete, contentDescription = null, modifier = Modifier.size(18.dp))
            Spacer(modifier = Modifier.size(8.dp))
            Text("Delete Selected ($deleteCount)")
        }

        LazyColumn(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            items(state.duplicateGroups, key = { it.id }) { group ->
                Card(
                    modifier = Modifier.fillMaxWidth(),
                    colors = CardDefaults.cardColors(containerColor = SurfaceCharcoal)
                ) {
                    Column(
                        modifier = Modifier.padding(12.dp),
                        verticalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        Text(group.reason, style = MaterialTheme.typography.labelMedium, color = AccentAmber)
                        group.tracks.forEach { track ->
                            val isKeep = track.path == group.keepPath
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Checkbox(
                                    checked = !isKeep && track.path in group.deletePaths,
                                    onCheckedChange = { onToggleDelete(group.id, track.path) },
                                    enabled = !isKeep
                                )
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(
                                        text = (if (isKeep) "[KEEP] " else "") + track.name,
                                        style = MaterialTheme.typography.bodySmall,
                                        fontWeight = if (isKeep) FontWeight.SemiBold else FontWeight.Normal,
                                        color = if (isKeep) AccentTeal else MaterialTheme.colorScheme.onSurface,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                    Text(
                                        text = "${formatSize(track.sizeBytes)} • ${track.path}",
                                        style = MaterialTheme.typography.labelSmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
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
    onSave: (String, String, String, String, String) -> Unit
) {
    var fileName by remember(track.path) { mutableStateOf(track.file.nameWithoutExtension) }
    var title by remember(track.path) { mutableStateOf(track.title) }
    var artist by remember(track.path) { mutableStateOf(track.artist) }
    var album by remember(track.path) { mutableStateOf(track.album) }
    var trackNum by remember(track.path) { mutableStateOf(track.trackNumber?.toString() ?: "") }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Edit & Rename Track") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(
                    value = fileName,
                    onValueChange = { fileName = it },
                    label = { Text("File name (.${track.extension})") },
                    singleLine = true
                )
                OutlinedTextField(
                    value = title,
                    onValueChange = { title = it },
                    label = { Text("Title") },
                    singleLine = true
                )
                OutlinedTextField(
                    value = artist,
                    onValueChange = { artist = it },
                    label = { Text("Artist") },
                    singleLine = true
                )
                OutlinedTextField(
                    value = album,
                    onValueChange = { album = it },
                    label = { Text("Album") },
                    singleLine = true
                )
                OutlinedTextField(
                    value = trackNum,
                    onValueChange = { trackNum = it },
                    label = { Text("Track # (optional)") },
                    singleLine = true
                )
            }
        },
        confirmButton = {
            TextButton(onClick = { onSave(fileName, title, artist, album, trackNum) }) {
                Text("Save", color = AccentTeal)
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("Cancel") }
        }
    )
}

@Composable
private fun BatchEditDialog(
    count: Int,
    onDismiss: () -> Unit,
    onApply: (String, String) -> Unit
) {
    var artist by remember { mutableStateOf("") }
    var album by remember { mutableStateOf("") }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Batch Edit ($count tracks)") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(
                    "Leave a field blank to keep each track's existing value.",
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
                OutlinedTextField(
                    value = artist,
                    onValueChange = { artist = it },
                    label = { Text("Artist (optional)") },
                    singleLine = true
                )
                OutlinedTextField(
                    value = album,
                    onValueChange = { album = it },
                    label = { Text("Album (optional)") },
                    singleLine = true
                )
            }
        },
        confirmButton = {
            TextButton(onClick = { onApply(artist, album) }) {
                Text("Apply", color = AccentTeal)
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("Cancel") }
        }
    )
}

@Composable
private fun PermissionPrompt(onGrantClick: () -> Unit) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(24.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp, Alignment.CenterVertically),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Icon(Icons.Default.MusicNote, contentDescription = null, modifier = Modifier.size(64.dp), tint = AccentTeal)
        Text("File Access Needed", style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
        Text(
            "Grant file access so MusicTidy can play, rename, edit, organize, and remove duplicate audio files on your device.",
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.Center
        )
        Button(onClick = onGrantClick) {
            Text("Grant File Access")
        }
    }
}

private fun formatSize(bytes: Long): String {
    val mb = bytes / (1024.0 * 1024.0)
    return if (mb >= 1.0) String.format("%.1f MB", mb) else "${bytes / 1024} KB"
}

private fun formatTime(ms: Long): String {
    val totalSec = (ms / 1000L).coerceAtLeast(0L)
    val mins = totalSec / 60L
    val secs = totalSec % 60L
    return String.format("%d:%02d", mins, secs)
}
