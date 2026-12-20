package tera.partners

import com.google.re2j.Pattern
import com.google.re2j.PatternSyntaxException
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive

internal data class PartnerSearchResults(
    val partners: List<PartnerSummary>,
    val error: String? = null,
)

private val words = Regex("\\s+")

internal suspend fun searchPartners(
    partners: List<PartnerSummary>,
    input: String,
    regex: Boolean,
): PartnerSearchResults {
    val query = input.trim()
    if (query.isEmpty()) return PartnerSearchResults(partners)
    val wrapped = query.length > 2 && query.first() == '/' && query.last() == '/'
    return if (regex || wrapped) {
        val pattern = if (wrapped) query.substring(1, query.lastIndex) else query
        try {
            val matcher = Pattern.compile(pattern, Pattern.CASE_INSENSITIVE)
            PartnerSearchResults(partners.filter {
                currentCoroutineContext().ensureActive()
                matcher.matcher(it.searchText()).find()
            })
        } catch (_: PatternSyntaxException) {
            PartnerSearchResults(emptyList(), "Invalid or unsupported regular expression.")
        }
    } else {
        val tokens = words.split(query.lowercase())
        val scored = partners.mapNotNull { partner ->
            currentCoroutineContext().ensureActive()
            val text = partner.searchText().lowercase()
            val scores = tokens.map { fuzzyScore(text, it) }
            if (scores.any { it == 0 }) null else partner to scores.sum()
        }
        PartnerSearchResults(scored.sortedByDescending { it.second }.map { it.first })
    }
}

private fun PartnerSummary.searchText() = "$title $searchDetails $relationshipTitle"

private fun fuzzyScore(text: String, token: String): Int {
    if (token in text) return 100 + token.length
    var matched = 0
    var previous = -1
    var gaps = 0
    for ((index, character) in text.withIndex()) {
        if (character == token[matched]) {
            if (previous >= 0 && index != previous + 1) gaps++
            previous = index
            matched++
            if (matched == token.length) return (50 - gaps * 5).coerceAtLeast(1)
        }
    }
    return 0
}
