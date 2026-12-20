package tera

import java.util.UUID

enum class AppTheme(val label: String) {
    roseQuartz("Rose Quartz"),
    sapphireMist("Sapphire Mist"),
}

enum class SharingMode(val label: String) {
    yes("Yes"),
    partial("Partial"),
    no("No"),
}

data class UserProfile(
    val uuid: String = UUID.randomUUID().toString(),
    val username: String,
    val age: Int?,
    val gender: String?,
    val pronouns: String?,
    val theme: AppTheme,
    val sharingMode: SharingMode,
    val avatar: ByteArray? = null,
)
