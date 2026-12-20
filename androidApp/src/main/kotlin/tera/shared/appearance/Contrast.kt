package tera.appearance

import kotlin.math.pow
import kotlin.math.roundToInt

/** WCAG sRGB contrast against an opaque background, including foreground alpha. */
internal fun contrastRatio(foreground: Int, background: Int): Double {
    val visible = blendColors(background, foreground, (foreground ushr 24) / 255.0)
    val first = relativeLuminance(visible)
    val second = relativeLuminance(background)
    return (maxOf(first, second) + 0.05) / (minOf(first, second) + 0.05)
}

/** Finds the smallest adjustment toward black or white that satisfies every supplied background. */
internal fun accessibleColor(preferred: Int, minimum: Double, vararg backgrounds: Int): Int {
    require(backgrounds.isNotEmpty())
    fun worst(color: Int) = backgrounds.minOf { contrastRatio(color, it) }

    if (worst(preferred) >= minimum) return preferred
    val black = 0xFF000000.toInt()
    val white = 0xFFFFFFFF.toInt()
    val adjustments = listOf(black, white).mapNotNull { endpoint ->
        if (worst(endpoint) < minimum) return@mapNotNull null
        var low = 0.0
        var high = 1.0
        repeat(18) {
            val middle = (low + high) / 2
            if (worst(blendColors(preferred, endpoint, middle)) >= minimum) high = middle else low = middle
        }
        high to blendColors(preferred, endpoint, high)
    }
    return adjustments.minByOrNull { it.first }?.second
        ?: if (worst(black) >= worst(white)) black else white
}

internal fun blendColors(base: Int, tint: Int, amount: Double): Int {
    fun mix(shift: Int) = (channel(base, shift) * (1 - amount) + channel(tint, shift) * amount).roundToInt()
    return opaqueRgb(mix(16), mix(8), mix(0))
}

internal fun opaqueRgb(red: Int, green: Int, blue: Int): Int =
    (0xFF shl 24) or (red shl 16) or (green shl 8) or blue

internal fun channel(color: Int, shift: Int) = (color ushr shift) and 0xFF

private fun relativeLuminance(color: Int): Double {
    fun linear(shift: Int): Double {
        val value = channel(color, shift) / 255.0
        return if (value <= 0.04045) value / 12.92 else ((value + 0.055) / 1.055).pow(2.4)
    }
    return 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0)
}
