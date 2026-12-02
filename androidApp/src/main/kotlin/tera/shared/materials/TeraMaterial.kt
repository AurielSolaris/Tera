package tera.materials

enum class TeraMaterial(val key: String, val label: String) {
    Solid("solid", "Solid"),
    Glassmorphism("glassmorphism", "Glassmorphism");

    companion object {
        fun fromKey(key: String?): TeraMaterial = entries.firstOrNull { it.key == key } ?: Solid
    }
}
