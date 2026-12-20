package tera.appearance

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import tera.AppTheme
import tera.AvatarImage

internal data class PortraitPalette(
    val canvas: Int,
    val panel: Int,
    val badge: Int,
    val heroStart: Int,
    val heroEnd: Int,
    val ink: Int,
    val label: Int,
    val accent: Int,
    val ring: Int,
)

internal fun portraitPalette(seed: Int, light: Boolean): PortraitPalette {
    val base = if (light) 0xFFFAFAFC.toInt() else 0xFF141520.toInt()
    val canvas = blendColors(base, seed, if (light) 0.06 else 0.10)
    val panel = blendColors(base, seed, if (light) 0.11 else 0.19)
    val badge = blendColors(base, seed, if (light) 0.19 else 0.25)
    val heroStart = blendColors(base, seed, if (light) 0.31 else 0.24)
    val heroEnd = blendColors(base, seed, if (light) 0.48 else 0.38)

    // Test the complete gradient rather than assuming the ring only touches one stop.
    val ringBackgrounds = IntArray(17) { blendColors(heroStart, heroEnd, it / 16.0) }
    val inkSeed = blendColors(seed, if (light) 0xFF101018.toInt() else 0xFFF6F7FF.toInt(), 0.92)
    val labelSeed = blendColors(seed, if (light) 0xFF373443.toInt() else 0xFFD6D5E4.toInt(), 0.72)
    return PortraitPalette(
        canvas = canvas,
        panel = panel,
        badge = badge,
        heroStart = heroStart,
        heroEnd = heroEnd,
        ink = accessibleColor(inkSeed, 7.0, canvas, panel),
        label = accessibleColor(labelSeed, 4.5, panel),
        accent = accessibleColor(seed, 4.5, canvas, panel, badge),
        ring = accessibleColor(seed, 3.0, *ringBackgrounds),
    )
}

internal data class PortraitAppearance(val bitmap: ImageBitmap?, val colors: PortraitPalette)
private data class PhotoSample(val bitmap: ImageBitmap, val seed: Int?)

@Composable
internal fun rememberPortraitAppearance(
    avatar: ByteArray?,
    theme: AppTheme,
    light: Boolean,
    decodePhoto: (ByteArray) -> ImageBitmap?,
): PortraitAppearance {
    val sample by produceState<PhotoSample?>(null, avatar) {
        value = null
        if (avatar != null) {
            value = withContext(Dispatchers.Default) {
                runCatching {
                    decodePhoto(avatar)?.let { bitmap ->
                        PhotoSample(bitmap, runCatching { dominantAvatarColor(bitmap) }.getOrNull())
                    }
                }.getOrNull()
            }
        }
    }
    val seed = sample?.seed ?: when (theme) {
        AppTheme.roseQuartz -> 0xFFC5648C.toInt()
        AppTheme.sapphireMist -> 0xFF6486D2.toInt()
    }
    val colors = remember(seed, light) { portraitPalette(seed, light) }
    return PortraitAppearance(sample?.bitmap, colors)
}

private fun dominantAvatarColor(image: ImageBitmap): Int? {
    val width = image.width
    val height = image.height
    val stepX = (width / 48).coerceAtLeast(1)
    val stepY = (height / 48).coerceAtLeast(1)
    val row = IntArray(width)
    val samples = ArrayList<Int>(2500)
    for (y in stepY / 2 until height step stepY) {
        image.readPixels(row, startY = y, width = width, height = 1, stride = width)
        for (x in stepX / 2 until width step stepX) samples.add(row[x])
    }
    return dominantAvatarColor(samples.toIntArray())
}

internal fun dominantAvatarColor(samples: IntArray): Int? {
    val weights = DoubleArray(12)
    val redTotals = DoubleArray(12)
    val greenTotals = DoubleArray(12)
    val blueTotals = DoubleArray(12)
    for (pixel in samples) {
        if (channel(pixel, 24) < 192) continue
        val red = channel(pixel, 16)
        val green = channel(pixel, 8)
        val blue = channel(pixel, 0)
        val high = maxOf(red, green, blue)
        val low = minOf(red, green, blue)
        val chroma = high - low
        if (chroma < 27 || high < 44) continue
        val hue = when (high) {
            red -> (green - blue).toDouble() / chroma
            green -> (blue - red).toDouble() / chroma + 2
            else -> (red - green).toDouble() / chroma + 4
        }
        val center = ((hue * 2).toInt() + 12) % 12
        val weight = chroma / 255.0
        for (offset in -1..1) {
            val bucket = (center + offset + 12) % 12
            val contribution = if (offset == 0) weight else weight * 0.45
            weights[bucket] += contribution
            redTotals[bucket] += red * contribution
            greenTotals[bucket] += green * contribution
            blueTotals[bucket] += blue * contribution
        }
    }
    val bucket = weights.indices.maxBy { weights[it] }
    val weight = weights[bucket]
    if (weight < maxOf(0.1, samples.size * 0.007)) return null
    return opaqueRgb(
        (redTotals[bucket] / weight).toInt(),
        (greenTotals[bucket] / weight).toInt(),
        (blueTotals[bucket] / weight).toInt(),
    )
}

@Composable
internal fun PortraitHero(name: String, appearance: PortraitAppearance) {
    val colors = appearance.colors
    Box(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(24.dp))
            .background(Brush.linearGradient(listOf(Color(colors.heroStart), Color(colors.heroEnd))))
            .drawBehind {
                val center = Offset(size.width / 2, size.height * 0.52f)
                val scale = minOf(size.width, size.height)
                val ring = Color(colors.ring)
                drawCircle(ring, scale * 0.48f, center, style = Stroke(1.dp.toPx()))
                drawCircle(ring, scale * 0.72f, center, style = Stroke(1.dp.toPx()))
            }
            .padding(vertical = 20.dp, horizontal = 12.dp),
        contentAlignment = Alignment.Center,
    ) {
        AvatarImage(name, appearance.bitmap, 168.dp, Color(colors.ring))
    }
}
