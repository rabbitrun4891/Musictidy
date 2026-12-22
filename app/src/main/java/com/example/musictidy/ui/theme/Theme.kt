package com.example.musictidy.ui.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

// Poweramp-inspired dark OLED aesthetic
val BgObsidian = Color(0xFF0C0E12)
val SurfaceCharcoal = Color(0xFF151820)
val SurfaceElevated = Color(0xFF1E222D)
val SurfaceHighlight = Color(0xFF282D3B)
val AccentTeal = Color(0xFF26E0C7)
val AccentAmber = Color(0xFFFFB74D)
val TextPrimary = Color(0xFFF3F5F8)
val TextSecondary = Color(0xFF9AA3B2)
val DangerCoral = Color(0xFFFF6B6B)

private val PowerampDarkColors = darkColorScheme(
    primary = AccentTeal,
    onPrimary = Color(0xFF04221E),
    secondary = AccentAmber,
    onSecondary = Color(0xFF2B1800),
    background = BgObsidian,
    onBackground = TextPrimary,
    surface = SurfaceCharcoal,
    onSurface = TextPrimary,
    surfaceVariant = SurfaceElevated,
    onSurfaceVariant = TextSecondary,
    error = DangerCoral,
    onError = Color(0xFF2D0A0A)
)

@Composable
fun MusicTidyTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = PowerampDarkColors,
        content = content
    )
}
