package com.cadence.app.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable

private val DarkColors = darkColorScheme(
    primary = CadenceColors.Accent,
    secondary = CadenceColors.Slate,
    background = CadenceColors.AppBackground,
    surface = CadenceColors.CardBackground,
    onBackground = androidx.compose.ui.graphics.Color.White,
    onSurface = androidx.compose.ui.graphics.Color.White
)

private val LightColors = lightColorScheme(
    primary = CadenceColors.Accent,
    secondary = CadenceColors.Slate,
    background = CadenceColors.AppBackgroundLight,
    surface = CadenceColors.CardBackgroundLight,
    onBackground = androidx.compose.ui.graphics.Color.Black,
    onSurface = androidx.compose.ui.graphics.Color.Black
)

/** Cadence theme: teal accent, flat surfaces. Colour ONLY in charts/graphics and change indicators. */
@Composable
fun CadenceTheme(
    darkTheme: Boolean = isSystemInDarkTheme(),
    content: @Composable () -> Unit
) {
    MaterialTheme(
        colorScheme = if (darkTheme) DarkColors else LightColors,
        content = content
    )
}
