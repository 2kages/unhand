package com.twokages.unhand.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Shapes
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineBreak
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.twokages.unhand.R

private val Geist = FontFamily(
    Font(R.font.geist_regular, FontWeight.Normal),
    Font(R.font.geist_medium, FontWeight.Medium),
    Font(R.font.geist_semibold, FontWeight.SemiBold),
)
private val GeistMono = FontFamily(Font(R.font.geistmono_regular))

private fun style(size: Int, line: Int, weight: FontWeight, tracking: Double = 0.0, font: FontFamily = Geist) = TextStyle(
    fontFamily = font, fontSize = size.sp, lineHeight = line.sp, fontWeight = weight, letterSpacing = tracking.sp,
    platformStyle = PlatformTextStyle(includeFontPadding = false),
    lineHeightStyle = LineHeightStyle(LineHeightStyle.Alignment.Center, LineHeightStyle.Trim.None),
    lineBreak = LineBreak.Paragraph,
)

/** The styles of `design/DESIGN.md`, section 4. Their size is fixed: see `MainActivity.attachBaseContext`. */
object Type {
    val display = style(32, 38, FontWeight.SemiBold, -0.96).copy(lineBreak = LineBreak.Heading)
    val title = style(26, 32, FontWeight.SemiBold, -0.65).copy(lineBreak = LineBreak.Heading)
    val headline = style(17, 23, FontWeight.SemiBold, -0.17)
    val body = style(16, 23, FontWeight.Normal, -0.08)
    val strong = body.copy(fontWeight = FontWeight.Medium)
    val button = style(16, 20, FontWeight.Medium, -0.08)
    val detail = style(14, 20, FontWeight.Normal)
    val label = style(13, 18, FontWeight.Medium)
    // Without the font's ligatures: they draw " --" of a command as one long dash, and a command is read letter by letter.
    val code = style(14, 20, FontWeight.Normal, font = GeistMono).copy(fontFeatureSettings = "\"liga\" 0, \"calt\" 0")
    val stamp = style(12, 16, FontWeight.Normal, font = GeistMono)
}

private val LocalColors = staticCompositionLocalOf { LIGHT }

val colors: Colors @Composable get() = LocalColors.current

@Composable
fun Theme(content: @Composable () -> Unit) {
    val isDark = isSystemInDarkTheme()
    val c = if (isDark) DARK else LIGHT
    val scheme = (if (isDark) darkColorScheme() else lightColorScheme()).copy(
        primary = c.ink, onPrimary = c.onInk,
        background = c.page, onBackground = c.ink, surface = c.page, onSurface = c.ink, onSurfaceVariant = c.ink2,
        surfaceContainerLow = c.surface, surfaceContainer = c.surface, surfaceContainerHigh = c.raised, surfaceContainerHighest = c.raised,
        secondaryContainer = c.raised, onSecondaryContainer = c.ink,
        outline = c.outline, outlineVariant = c.hairline,
        error = c.fail, onError = c.surface, errorContainer = c.failSoft, onErrorContainer = c.ink,
        surfaceTint = Color.Transparent, scrim = c.scrim,
    )
    val type = Typography(headlineSmall = Type.headline, titleLarge = Type.headline, bodyLarge = Type.body, bodyMedium = Type.detail, labelLarge = Type.button)
    CompositionLocalProvider(LocalColors provides c) {
        MaterialTheme(scheme, Shapes(medium = RoundedCornerShape(22.dp), extraLarge = RoundedCornerShape(28.dp)), type, content)
    }
}
