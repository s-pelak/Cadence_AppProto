package com.cadence.app.ui.theme

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp

/**
 * DesignTokens — hand-port of Swift `Cadence/Views/Components/DesignTokens.swift`.
 *
 * - Locked accent teal (#0E7C86) and the sport / readiness colour systems.
 * - Typography: Archivo for display and numbers (falls back to the
 *   system font automatically when the font files are absent), system
 *   sans for body text.
 * - Layout tokens: screen padding, card padding, corner radius, spacing.
 *
 * FONT NOTE: Archivo font files are NOT bundled in this tree (binary
 * assets can't go through the push tool). Until they are added under
 * app/src/main/res/font/ and referenced here, display type renders in
 * the system font — nothing breaks. Do not ship a public build on the
 * fallback without adding the files.
 *
 * COLOUR NOTE: the readiness hex values below are PROPOSED starting
 * values (the spec locks the colour *names* and relationships, not the
 * hexes). The accent teal #0E7C86 is locked. The slate gradient start
 * is UNDECIDED in the spec; the value below is a proposal.
 */
object CadenceColors {
    /** Locked app accent teal. */
    val Accent = Color(0xFF0E7C86)

    /** PROPOSED slate start of the logo gradient (slate -> teal, left to right). */
    val Slate = Color(0xFF475569)

    /** The five logo-bar gradient steps, slate -> teal, left to right. */
    val LogoGradient = listOf(
        Color(0xFF475569), Color(0xFF3B6B74), Color(0xFF2B7A80),
        Color(0xFF1B7D84), Color(0xFF0E7C86)
    )

    // Sport colours (locked — used consistently everywhere)
    val SportCycling = Color(0xFF38BDF8) // sky blue
    val SportRunning = Color(0xFF22C55E) // green
    val SportSwimming = Color(0xFF8B5CF6) // violet
    val SportStrength = Color(0xFFF97316) // orange

    // Readiness colours (locked mapping; hex values PROPOSED)
    val ReadinessPoor = Color(0xFFEF4444) // red, 1-24
    val ReadinessLow = Color(0xFFF97316) // orange, 25-49
    val ReadinessModerate = Color(0xFFEAB308) // yellow, 50-74
    val ReadinessHigh = Color(0xFF22C55E) // green, 75-94
    val ReadinessPrime = Color(0xFF3B82F6) // blue, 95-100

    // Surfaces — flat solid grey cards. Colour ONLY in charts/graphics
    // and change indicators; everything else white/grey text on flat grey.
    val CardBackground = Color(0xFF2A2A2E) // dark theme card surface
    val CardBackgroundLight = Color(0xFFF2F2F7) // light theme card surface
    val AppBackground = Color(0xFF000000)
    val AppBackgroundLight = Color(0xFFFFFFFF)
}

/** Typography: Archivo for display and numbers, system sans for body. */
object CadenceTypography {
    /**
     * Archivo. Font files are NOT bundled yet — see the note above.
     * Add archivo_regular/bold .ttf files under res/font/ and replace
     * FontFamily.Default here with FontFamily(Font(R.font.archivo...)).
     */
    val Display: FontFamily = FontFamily.Default
    val Numbers: FontFamily = FontFamily.Default
    val Body: FontFamily = FontFamily.Default
}

/** Spacing / radius tokens. Values are the style guide's PROPOSED set. */
object CadenceLayout {
    val ScreenPadding = 16.dp
    val CardPadding = 16.dp
    val CardSpacing = 12.dp
    val CardRadius = 20.dp
    val MinTouchTarget = 44.dp
}
