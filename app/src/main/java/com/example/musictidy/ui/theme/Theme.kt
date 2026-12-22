package com.example.musictidy.ui.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

// Poweramp OLED Dark palette
val BgBlack = Color(0xFF000000)
val SurfaceCard = Color(0xFF13151B)
val SurfaceElevated = Color(0xFF1C1F28)
val SurfaceMini = Color(0xFF181B24)
val AccentBlue = Color(0xFF6B8FD6)
val AccentTeal = Color(0xFF26E0C7)
val AccentAmber = Color(0xFFFFB74D)
val BadgeAllSongs = Color(0xFF8AA4D6)
val BadgeFolders = Color(0xFF5D8ED6)
val BadgeAlbums = Color(0xFF7B7AD6)
val BadgeArtists = Color(0xFF9178B8)
val BadgePlaylists = Color(0xFF8A5E4B)
val BadgeRecentPlayed = Color(0xFF6B65B8)
val BadgeRecentAdded = Color(0xFF6B8260)
val TextPrimary = Color(0xFFF4F6FA)
val TextSecondary = Color(0xFF98A0B0)
val DangerCoral = Color(0xFFFF6B6B)

private val PowerampColors = darkColorScheme(
    primary = AccentTeal,
    onPrimary = Color(0xFF04221E),
    secondary = AccentAmber,
    onSecondary = Color(0xFF2B1800),
    background = BgBlack,
    onBackground = TextPrimary,
    surface = SurfaceCard,
    onSurface = TextPrimary,
    surfaceVariant = SurfaceElevated,
    onSurfaceVariant = TextSecondary,
    error = DangerCoral,
    onError = Color(0xFF2D0A0A)
)

@Composable
fun MusicTidyTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = PowerampColors,
        content = content
    )
}
