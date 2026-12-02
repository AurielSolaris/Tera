package tera

enum class ColorMode(val key: String, val label: String) {
    Light("light", "Light"),
    Dark("dark", "Dark");

    companion object {
        fun fromKey(key: String?): ColorMode = entries.firstOrNull { it.key == key } ?: Light
    }
}
