package com.cadence.app.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.cadence.app.ui.theme.CadenceColors
import com.cadence.app.ui.theme.CadenceLayout
import com.cadence.app.ui.theme.CadenceTypography

/**
 * Shared primitives — hand-port of Swift `Cadence/Views/Components/*`.
 * Flat solid-grey card — glass is reserved for the tab bar, the pinned
 * header, and pinned bars only, never cards.
 */

/** Flat solid-grey card. */
@Composable
fun CadenceCard(
    modifier: Modifier = Modifier,
    onClick: (() -> Unit)? = null,
    content: @Composable () -> Unit
) {
    val base = Modifier
        .fillMaxWidth()
        .clip(RoundedCornerShape(CadenceLayout.CardRadius))
        .background(MaterialTheme.colorScheme.surface)
        .padding(CadenceLayout.CardPadding)
    Column(
        modifier = if (onClick != null) base.clickable { onClick() } else base.then(modifier),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) { content() }
}

/** Card headline style: bold, one line where possible. */
@Composable
fun CadenceCardTitle(text: String) {
    Text(
        text = text,
        fontSize = 20.sp,
        fontWeight = FontWeight.SemiBold,
        maxLines = 1
    )
}

/** A number is the hero: the value is large and bold, the unit is smaller and dimmer. Power-to-weight is always in watts per kilogram. */
@Composable
fun HeroNumber(value: String, unit: String, sizeSp: Int = 34) {
    Row(verticalAlignment = Alignment.Bottom) {
        Text(
            text = value,
            fontFamily = CadenceTypography.Numbers,
            fontSize = sizeSp.sp,
            fontWeight = FontWeight.Bold
        )
        Text(
            text = " $unit",
            fontSize = (sizeSp * 0.6).sp,
            fontWeight = FontWeight.Medium,
            color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f)
        )
    }
}

/** Fully rounded pill. */
@Composable
fun Pill(text: String, color: Color = CadenceColors.Accent, onClick: (() -> Unit)? = null) {
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(999.dp))
            .background(color.copy(alpha = 0.2f))
            .then(if (onClick != null) Modifier.clickable { onClick() } else Modifier)
            .padding(horizontal = 12.dp, vertical = 6.dp)
    ) {
        Text(text = text, color = color, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
    }
}

/** The five logo bars, slate -> teal, different heights trending up, bottom-justified. */
@Composable
fun LogoBars(modifier: Modifier = Modifier) {
    val heights = listOf(12.dp, 18.dp, 24.dp, 30.dp, 36.dp)
    Row(
        modifier = modifier,
        horizontalArrangement = Arrangement.spacedBy(3.dp),
        verticalAlignment = Alignment.Bottom
    ) {
        heights.forEachIndexed { i, h ->
            Box(
                modifier = Modifier
                    .size(width = 8.dp, height = h)
                    .clip(RoundedCornerShape(2.dp))
                    .background(CadenceColors.LogoGradient[i])
            )
        }
    }
}

/** Honest empty state: plain words, no made-up number. */
@Composable
fun EmptyState(text: String) {
    Text(
        text = text,
        color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f),
        fontSize = 15.sp
    )
}
