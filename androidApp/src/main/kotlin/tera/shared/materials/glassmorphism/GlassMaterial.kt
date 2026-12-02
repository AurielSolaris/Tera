package tera.materials.glassmorphism

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import tera.AppTheme

fun AppTheme.liquidGlassTint(dark: Boolean = false): Color = when (this) {
    AppTheme.roseQuartz -> if (dark) Color(0xFFFFB5CB) else Color(0xFF96395D)
    AppTheme.sapphireMist -> if (dark) Color(0xFFACCFFF) else Color(0xFF173C79)
}

fun Modifier.liquidGlass(
    shape: RoundedCornerShape,
    theme: AppTheme,
    dark: Boolean,
    focused: Boolean = false,
): Modifier {
    val tint = when (theme) {
        AppTheme.roseQuartz -> if (dark) Color(0xFF633751) else Color(0xFFDC9FB5)
        AppTheme.sapphireMist -> if (dark) Color(0xFF304E78) else Color(0xFF91B4E6)
    }
    val background = when (theme) {
        AppTheme.roseQuartz -> if (dark) Color(0xFF392435) else Color(0xFFFFF1F4)
        AppTheme.sapphireMist -> if (dark) Color(0xFF24324C) else Color(0xFFE9F3FF)
    }
    val rim = if (dark) theme.liquidGlassTint(true).copy(alpha = 0.65f) else Color.White
    return shadow(3.dp, shape, clip = false)
        .background(
            Brush.linearGradient(
                0f to background.copy(alpha = 0.84f),
                0.48f to tint.copy(alpha = 0.64f),
                1f to background.copy(alpha = 0.86f),
            ),
            shape,
        )
        .border(
            if (focused) 3.dp else 1.dp,
            if (focused) Brush.linearGradient(listOf(theme.liquidGlassTint(dark), theme.liquidGlassTint(dark)))
            else Brush.linearGradient(listOf(rim, tint, rim)),
            shape,
        )
}
