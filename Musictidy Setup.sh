#!/usr/bin/env bash
set -e

echo "Creating MusicTidy Android project..."
mkdir -p .github/workflows
mkdir -p gradle
mkdir -p app/src/main/java/com/example/musictidy/data
mkdir -p app/src/main/java/com/example/musictidy/ui/theme
mkdir -p app/src/main/res/values

cat << 'MUSICTIDY_EOF' > ".github/workflows/build-apk.yml"
name: Build MusicTidy APK

on:
  push:
    branches: [ main, master ]
  workflow_dispatch:

jobs:
  build:
    runs-on: ubuntu-latest

    steps:
      - name: Check out repository
        uses: actions/checkout@v4

      - name: Set up JDK 17
        uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: '17'

      - name: Accept Android SDK licenses & install API 35
        run: |
          SDKM=$(command -v sdkmanager || find "$ANDROID_HOME/cmdline-tools" -name sdkmanager | head -n 1)
          yes | "$SDKM" --licenses > /dev/null || true
          "$SDKM" "platforms;android-35" "build-tools;35.0.0"

      - name: Set up Gradle
        uses: gradle/actions/setup-gradle@v4
        with:
          gradle-version: '8.10.2'

      - name: Build Debug APK
        run: gradle assembleDebug --no-daemon

      - name: Upload Debug APK artifact
        uses: actions/upload-artifact@v4
        with:
          name: MusicTidy-debug-apk
          path: app/build/outputs/apk/debug/*.apk
          retention-days: 14
MUSICTIDY_EOF

cat << 'MUSICTIDY_EOF' > "settings.gradle.kts"
pluginManagement {
    repositories {
        google {
            content {
                includeGroupByRegex("com\\.android.*")
                includeGroupByRegex("com\\.google.*")
                includeGroupByRegex("androidx.*")
            }
        }
        mavenCentral()
        gradlePluginPortal()
    }
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}

rootProject.name = "MusicTidy"
include(":app")
MUSICTIDY_EOF

cat << 'MUSICTIDY_EOF' > "build.gradle.kts"
plugins {
    alias(libs.plugins.android.application) apply false
    alias(libs.plugins.kotlin.android) apply false
    alias(libs.plugins.kotlin.compose) apply false
}
MUSICTIDY_EOF

cat << 'MUSICTIDY_EOF' > "gradle.properties"
org.gradle.jvmargs=-Xmx2048m -Dfile.encoding=UTF-8
android.useAndroidX=true
kotlin.code.style=official
android.nonTransitiveRClass=true
MUSICTIDY_EOF

cat << 'MUSICTIDY_EOF' > "gradle/libs.versions.toml"
[versions]
agp = "8.7.3"
kotlin = "2.0.21"
coreKtx = "1.15.0"
lifecycleRuntimeKtx = "2.8.7"
activityCompose = "1.9.3"
composeBom = "2024.12.01"
coroutines = "1.9.0"

[libraries]
androidx-core-ktx = { group = "androidx.core", name = "core-ktx", version.ref = "coreKtx" }
androidx-lifecycle-runtime-ktx = { group = "androidx.lifecycle", name = "lifecycle-runtime-ktx", version.ref = "lifecycleRuntimeKtx" }
androidx-lifecycle-viewmodel-compose = { group = "androidx.lifecycle", name = "lifecycle-viewmodel-compose", version.ref = "lifecycleRuntimeKtx" }
androidx-activity-compose = { group = "androidx.activity", name = "activity-compose", version.ref = "activityCompose" }
androidx-compose-bom = { group = "androidx.compose", name = "compose-bom", version.ref = "composeBom" }
androidx-ui = { group = "androidx.compose.ui", name = "ui" }
androidx-ui-graphics = { group = "androidx.compose.ui", name = "ui-graphics" }
androidx-ui-tooling = { group = "androidx.compose.ui", name = "ui-tooling" }
androidx-ui-tooling-preview = { group = "androidx.compose.ui", name = "ui-tooling-preview" }
androidx-material3 = { group = "androidx.compose.material3", name = "material3" }
androidx-material-icons-extended = { group = "androidx.compose.material", name = "material-icons-extended" }
kotlinx-coroutines-android = { group = "org.jetbrains.kotlinx", name = "kotlinx-coroutines-android", version.ref = "coroutines" }

[plugins]
android-application = { id = "com.android.application", version.ref = "agp" }
kotlin-android = { id = "org.jetbrains.kotlin.android", version.ref = "kotlin" }
kotlin-compose = { id = "org.jetbrains.kotlin.plugin.compose", version.ref = "kotlin" }
MUSICTIDY_EOF

cat << 'MUSICTIDY_EOF' > "app/build.gradle.kts"
plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.android)
    alias(libs.plugins.kotlin.compose)
}

android {
    namespace = "com.example.musictidy"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.example.musictidy"
        minSdk = 24
        targetSdk = 35
        versionCode = 1
        versionName = "1.0.0"
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }

    buildFeatures {
        compose = true
    }

    packaging {
        resources {
            excludes += "/META-INF/{AL2.0,LGPL2.1}"
        }
    }
}

dependencies {
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.lifecycle.runtime.ktx)
    implementation(libs.androidx.lifecycle.viewmodel.compose)
    implementation(libs.androidx.activity.compose)
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.ui)
    implementation(libs.androidx.ui.graphics)
    implementation(libs.androidx.ui.tooling.preview)
    implementation(libs.androidx.material3)
    implementation(libs.androidx.material.icons.extended)
    implementation(libs.kotlinx.coroutines.android)

    debugImplementation(libs.androidx.ui.tooling)
}
MUSICTIDY_EOF

cat << 'MUSICTIDY_EOF' > "app/proguard-rules.pro"
# MusicTidy ProGuard rules
MUSICTIDY_EOF

cat << 'MUSICTIDY_EOF' > "app/src/main/AndroidManifest.xml"
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:tools="http://schemas.android.com/tools">

    <uses-permission android:name="android.permission.READ_MEDIA_AUDIO" />
    <uses-permission
        android:name="android.permission.READ_EXTERNAL_STORAGE"
        android:maxSdkVersion="32" />
    <uses-permission
        android:name="android.permission.WRITE_EXTERNAL_STORAGE"
        android:maxSdkVersion="29" />
    <!-- Needed for moving, renaming, and organizing audio files across folders on Android 11+ -->
    <uses-permission
        android:name="android.permission.MANAGE_EXTERNAL_STORAGE"
        tools:ignore="ScopedStorage" />

    <application
        android:allowBackup="true"
        android:label="@string/app_name"
        android:supportsRtl="true"
        android:theme="@style/Theme.MusicTidy"
        android:requestLegacyExternalStorage="true">

        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:theme="@style/Theme.MusicTidy">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
    </application>
</manifest>
MUSICTIDY_EOF

cat << 'MUSICTIDY_EOF' > "app/src/main/res/values/strings.xml"
<resources>
    <string name="app_name">MusicTidy</string>
</resources>
MUSICTIDY_EOF

cat << 'MUSICTIDY_EOF' > "app/src/main/res/values/themes.xml"
<resources>
    <style name="Theme.MusicTidy" parent="android:Theme.Material.Light.NoActionBar" />
</resources>
MUSICTIDY_EOF

cat << 'MUSICTIDY_EOF' > "app/src/main/java/com/example/musictidy/MainActivity.kt"
package com.example.musictidy

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import com.example.musictidy.ui.MainScreen
import com.example.musictidy.ui.MainViewModel
import com.example.musictidy.ui.theme.MusicTidyTheme

class MainActivity : ComponentActivity() {

    private val viewModel: MainViewModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            MusicTidyTheme {
                MainScreen(viewModel = viewModel)
            }
        }
    }

    override fun onResume() {
        super.onResume()
        viewModel.refreshPermissionState()
    }
}
MUSICTIDY_EOF

cat << 'MUSICTIDY_EOF' > "app/src/main/java/com/example/musictidy/data/MusicModels.kt"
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
MUSICTIDY_EOF

cat << 'MUSICTIDY_EOF' > "app/src/main/java/com/example/musictidy/data/MusicRepository.kt"
package com.example.musictidy.data

import android.content.Context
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

    suspend fun scanAllMusic(
        onProgress: (scannedCount: Int) -> Unit
    ): List<TrackItem> = withContext(Dispatchers.IO) {
        val root = Environment.getExternalStorageDirectory()
        val found = mutableListOf<File>()

        collectAudioFiles(root, found)

        val tracks = mutableListOf<TrackItem>()
        val retriever = MediaMetadataRetriever()
        try {
            found.forEachIndexed { index, file ->
                val track = readTrackMetadata(file, retriever)
                if (track != null) tracks.add(track)
                if (index % 10 == 0 || index == found.lastIndex) {
                    onProgress(index + 1)
                }
            }
        } finally {
            runCatching { retriever.release() }
        }
        tracks.sortedBy { it.name.lowercase() }
    }

    private fun collectAudioFiles(dir: File, out: MutableList<File>) {
        if (!dir.exists() || !dir.canRead()) return
        val name = dir.name
        // Skip system/hidden/app-private directories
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

    private fun readTrackMetadata(file: File, retriever: MediaMetadataRetriever): TrackItem? {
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
            // Fall back to filename if tags can't be read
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

        // 1. Exact duplicates: group by file size first, then SHA-256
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

        // 2. Likely duplicates by Artist + Title + similar duration (within 2 seconds)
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
MUSICTIDY_EOF

cat << 'MUSICTIDY_EOF' > "app/src/main/java/com/example/musictidy/ui/MainViewModel.kt"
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
MUSICTIDY_EOF

cat << 'MUSICTIDY_EOF' > "app/src/main/java/com/example/musictidy/ui/MainScreen.kt"
package com.example.musictidy.ui

import android.Manifest
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.DriveFileMove
import androidx.compose.material.icons.filled.MusicNote
import androidx.compose.material.icons.filled.Refresh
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
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Switch
import androidx.compose.material3.Tab
import androidx.compose.material3.TabRow
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.example.musictidy.data.RenamePattern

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
        topBar = {
            TopAppBar(
                title = { Text("MusicTidy") },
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
    ) { innerPadding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
        ) {
            if (!state.hasFullAccess) {
                Column(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(24.dp),
                    verticalArrangement = Arrangement.spacedBy(16.dp, Alignment.CenterVertically),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Icon(
                        Icons.Default.MusicNote,
                        contentDescription = null,
                        modifier = Modifier.size(56.dp),
                        tint = MaterialTheme.colorScheme.primary
                    )
                    Text(
                        "File Access Needed",
                        style = MaterialTheme.typography.headlineSmall,
                        fontWeight = FontWeight.SemiBold
                    )
                    Text(
                        "To rename, organize into folders, and delete duplicate music files across your device, grant file access.",
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                    Button(
                        onClick = {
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
                    ) {
                        Text("Grant File Access")
                    }
                }
                return@Scaffold
            }

            TabRow(selectedTabIndex = state.selectedTab.ordinal) {
                Tab(
                    selected = state.selectedTab == TidyTab.LIBRARY,
                    onClick = { viewModel.onTabSelected(TidyTab.LIBRARY) },
                    text = { Text("Library (${state.tracks.size})") }
                )
                Tab(
                    selected = state.selectedTab == TidyTab.ORGANIZE,
                    onClick = { viewModel.onTabSelected(TidyTab.ORGANIZE) },
                    text = { Text("Organize (${state.organizePlan.size})") }
                )
                Tab(
                    selected = state.selectedTab == TidyTab.DUPLICATES,
                    onClick = { viewModel.onTabSelected(TidyTab.DUPLICATES) },
                    text = { Text("Dupes (${state.duplicateGroups.size})") }
                )
            }

            state.statusMessage?.let { msg ->
                Text(
                    text = msg,
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.primary
                )
            }
            state.errorMessage?.let { err ->
                Text(
                    text = err,
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.error
                )
            }

            when (state.selectedTab) {
                TidyTab.LIBRARY -> {
                    Column(
                        modifier = Modifier
                            .fillMaxSize()
                            .padding(horizontal = 16.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Spacer(modifier = Modifier.size(4.dp))
                        Button(
                            onClick = { viewModel.scanLibrary() },
                            modifier = Modifier.fillMaxWidth(),
                            enabled = !state.isScanning && !state.isBusy
                        ) {
                            if (state.isScanning) {
                                CircularProgressIndicator(
                                    modifier = Modifier.size(16.dp),
                                    strokeWidth = 2.dp
                                )
                                Spacer(modifier = Modifier.size(8.dp))
                                Text("Scanning (${state.scannedCount})...")
                            } else {
                                Text(if (state.tracks.isEmpty()) "Scan Music Files" else "Rescan Music Files")
                            }
                        }

                        LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            items(state.tracks, key = { it.path }) { track ->
                                Card(
                                    modifier = Modifier.fillMaxWidth(),
                                    colors = CardDefaults.cardColors(
                                        containerColor = MaterialTheme.colorScheme.surfaceVariant
                                    )
                                ) {
                                    Column(modifier = Modifier.padding(12.dp)) {
                                        Text(
                                            text = track.title,
                                            style = MaterialTheme.typography.titleSmall,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis
                                        )
                                        Text(
                                            text = "${track.artist} • ${track.album} • ${formatSize(track.sizeBytes)}",
                                            style = MaterialTheme.typography.bodySmall,
                                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis
                                        )
                                        Text(
                                            text = track.name,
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

                TidyTab.ORGANIZE -> {
                    val selectedCount = state.organizePlan.count { it.selected }
                    Column(
                        modifier = Modifier
                            .fillMaxSize()
                            .padding(horizontal = 16.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Spacer(modifier = Modifier.size(4.dp))
                        FlowRow(
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                            verticalArrangement = Arrangement.spacedBy(4.dp)
                        ) {
                            RenamePattern.entries.forEach { pattern ->
                                FilterChip(
                                    selected = state.renamePattern == pattern,
                                    onClick = { viewModel.onPatternChanged(pattern) },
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
                            Switch(
                                checked = state.organizeIntoFolders,
                                onCheckedChange = viewModel::onOrganizeFoldersToggled
                            )
                        }

                        Button(
                            onClick = { viewModel.applyOrganizeChanges() },
                            modifier = Modifier.fillMaxWidth(),
                            enabled = selectedCount > 0 && !state.isBusy
                        ) {
                            Icon(Icons.Default.DriveFileMove, contentDescription = null, modifier = Modifier.size(18.dp))
                            Spacer(modifier = Modifier.size(8.dp))
                            Text("Apply ($selectedCount files)")
                        }

                        LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            items(state.organizePlan, key = { it.track.path }) { change ->
                                Card(modifier = Modifier.fillMaxWidth()) {
                                    Row(
                                        modifier = Modifier.padding(8.dp),
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Checkbox(
                                            checked = change.selected,
                                            onCheckedChange = { viewModel.toggleOrganizeItem(change.track.path) }
                                        )
                                        Column(modifier = Modifier.weight(1f)) {
                                            Text(
                                                text = change.track.name,
                                                style = MaterialTheme.typography.bodySmall,
                                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis
                                            )
                                            Text(
                                                text = "→ ${change.targetName}",
                                                style = MaterialTheme.typography.titleSmall,
                                                maxLines = 2,
                                                overflow = TextOverflow.Ellipsis
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                TidyTab.DUPLICATES -> {
                    val deleteCount = state.duplicateGroups.sumOf { it.deletePaths.size }
                    Column(
                        modifier = Modifier
                            .fillMaxSize()
                            .padding(horizontal = 16.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Spacer(modifier = Modifier.size(4.dp))
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.SpaceBetween
                        ) {
                            Text("Also match same Artist + Title", style = MaterialTheme.typography.bodyMedium)
                            Switch(
                                checked = state.includeSimilarDuplicates,
                                onCheckedChange = viewModel::onIncludeSimilarToggled
                            )
                        }

                        Button(
                            onClick = { showDeleteConfirm = true },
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
                                    colors = CardDefaults.cardColors(
                                        containerColor = MaterialTheme.colorScheme.surfaceVariant
                                    )
                                ) {
                                    Column(
                                        modifier = Modifier.padding(12.dp),
                                        verticalArrangement = Arrangement.spacedBy(6.dp)
                                    ) {
                                        Text(
                                            text = group.reason,
                                            style = MaterialTheme.typography.labelMedium,
                                            color = MaterialTheme.colorScheme.primary
                                        )
                                        group.tracks.forEach { track ->
                                            val isKeep = track.path == group.keepPath
                                            Row(
                                                modifier = Modifier.fillMaxWidth(),
                                                verticalAlignment = Alignment.CenterVertically
                                            ) {
                                                Checkbox(
                                                    checked = !isKeep && track.path in group.deletePaths,
                                                    onCheckedChange = { viewModel.toggleDuplicateDelete(group.id, track.path) },
                                                    enabled = !isKeep
                                                )
                                                Column(modifier = Modifier.weight(1f)) {
                                                    Text(
                                                        text = (if (isKeep) "[KEEP] " else "") + track.name,
                                                        style = MaterialTheme.typography.bodySmall,
                                                        fontWeight = if (isKeep) FontWeight.SemiBold else FontWeight.Normal,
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
            }
        }
    }
}

private fun formatSize(bytes: Long): String {
    val mb = bytes / (1024.0 * 1024.0)
    return if (mb >= 1.0) String.format("%.1f MB", mb) else "${bytes / 1024} KB"
}
MUSICTIDY_EOF

cat << 'MUSICTIDY_EOF' > "app/src/main/java/com/example/musictidy/ui/theme/Theme.kt"
package com.example.musictidy.ui.theme

import android.os.Build
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.dynamicDarkColorScheme
import androidx.compose.material3.dynamicLightColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext

private val LightColors = lightColorScheme(
    primary = Color(0xFF0F766E),
    secondary = Color(0xFF475569)
)

private val DarkColors = darkColorScheme(
    primary = Color(0xFF5EEAD4),
    secondary = Color(0xFF94A3B8)
)

@Composable
fun MusicTidyTheme(
    darkTheme: Boolean = isSystemInDarkTheme(),
    dynamicColor: Boolean = true,
    content: @Composable () -> Unit
) {
    val colorScheme = when {
        dynamicColor && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S -> {
            val context = LocalContext.current
            if (darkTheme) dynamicDarkColorScheme(context) else dynamicLightColorScheme(context)
        }
        darkTheme -> DarkColors
        else -> LightColors
    }

    MaterialTheme(
        colorScheme = colorScheme,
        content = content
    )
}
MUSICTIDY_EOF

git add .
git commit -m "Create MusicTidy Android app" || true
git push
echo "Done! Check More -> Actions on GitHub for MusicTidy-debug-apk."