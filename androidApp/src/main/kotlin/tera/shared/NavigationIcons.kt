package tera

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.unit.dp

internal val HomeIcon = navigationIcon(
    "Home",
    "M3 10.1 11 3.3l8 6.8v7.5c0 .6-.5 1.1-1.1 1.1H4.1c-.6 0-1.1-.5-1.1-1.1zM8.6 18.7v-5.3h4.8v5.3",
)

internal val SettingsIcon = navigationIcon(
    "Settings",
    "M3 5.5h7.1m4.4 0H19M3 11h2.5m4.4 0H19M3 16.5h9.1m4.4 0H19",
    "M10.1 5.5a2.2 2.2 0 1 0 4.4 0a2.2 2.2 0 1 0-4.4 0z",
    "M5.5 11a2.2 2.2 0 1 0 4.4 0a2.2 2.2 0 1 0-4.4 0z",
    "M12.1 16.5a2.2 2.2 0 1 0 4.4 0a2.2 2.2 0 1 0-4.4 0z",
)

internal val ProfileIcon = navigationIcon(
    "Profile",
    "M7.6 7a3.4 3.4 0 1 0 6.8 0a3.4 3.4 0 1 0-6.8 0z",
    "M3.4 19v-1.2c0-3.3 3.3-5.4 7.6-5.4s7.6 2.1 7.6 5.4V19z",
)

internal val PartnersIcon = navigationIcon(
    "Partners",
    "M4.6 7.2a2.8 2.8 0 1 0 5.6 0a2.8 2.8 0 1 0-5.6 0z",
    "M12.3 7.2a2.8 2.8 0 1 0 5.6 0a2.8 2.8 0 1 0-5.6 0z",
    "M2.8 18.6v-1.9c0-2.3 1.9-4.2 4.6-4.2s4.6 1.9 4.6 4.2v1.9zM14.7 18.6h4.5v-1.9c0-2.3-1.4-4.2-4.1-4.2-.5 0-1 .1-1.5.3",
)

internal val BackIcon = navigationIcon("Back", "M13.8 5.2 8 11l5.8 5.8")

internal val EditIcon = navigationIcon("Edit", "M4.2 14.9 14.7 4.4a1.8 1.8 0 0 1 2.5 0l.5.5a1.8 1.8 0 0 1 0 2.5L7.2 17.9l-3.8.9zM12.8 6.3l3 3")

internal val DeleteIcon = navigationIcon("Delete", "M4.2 6.8h13.6M8.1 6.8V4.3h5.8v2.5m2.6 0-.8 11.5a1 1 0 0 1-1 .9H7.3a1 1 0 0 1-1-.9L5.5 6.8m4 3.1v5.9m3-5.9v5.9")

internal val LoreIcon = navigationIcon("Lore", "M11 18.4c-2.6-1.7-5.3-2.1-8-1.2V5c2.7-.9 5.4-.5 8 1.2 2.6-1.7 5.3-2.1 8-1.2v12.2c-2.7-.9-5.4-.5-8 1.2zM11 6.2v12.2M5.8 8.4c1.1-.1 2 .1 2.9.6m-2.9 2.4c1.1-.1 2 .1 2.9.6m4.6-3c.9-.5 1.8-.7 2.9-.6m-2.9 3.6c.9-.5 1.8-.7 2.9-.6")

internal val ChatIcon = navigationIcon("Chat", "M4.5 4.5h13a1.5 1.5 0 0 1 1.5 1.5v8.5a1.5 1.5 0 0 1-1.5 1.5H9l-5 3v-3a1.5 1.5 0 0 1-1-1.5V6a1.5 1.5 0 0 1 1.5-1.5zM7.2 9h7.6m-7.6 3.2h4.8")

internal val StarIcon = navigationIcon("Star", "M11 3 13.4 8.2l5.6 0.7-4.1 3.9 1 5.7L11 15.7l-4.9 2.8 1-5.7L3 8.9l5.6-.7z")

internal val StarredIcon = navigationIcon("Starred", "M11 3 13.4 8.2l5.6 0.7-4.1 3.9 1 5.7L11 15.7l-4.9 2.8 1-5.7L3 8.9l5.6-.7z", filled = true)

internal val TrophyIcon = navigationIcon(
    "Trophy",
    "M6.8 3.6h8.4v6.1a4.2 4.2 0 0 1-8.4 0z",
    "M6.8 5.6H3.2v1.8a3.7 3.7 0 0 0 3.7 3.7m8.3-5.5h3.6v1.8a3.7 3.7 0 0 1-3.7 3.7M11 13.9v4.5m-3.7 0h7.4",
)

private fun navigationIcon(name: String, vararg paths: String, filled: Boolean = false): ImageVector {
    val vector = ImageVector.Builder(name, 22.dp, 22.dp, 22f, 22f)
    for (path in paths) {
        vector.addPath(
            pathData = PathParser().parsePathString(path).toNodes(),
            fill = if (filled) SolidColor(Color.Black) else null,
            stroke = SolidColor(Color.Black),
            strokeLineWidth = 1.65f,
            strokeLineCap = StrokeCap.Round,
            strokeLineJoin = StrokeJoin.Round,
        )
    }
    return vector.build()
}
