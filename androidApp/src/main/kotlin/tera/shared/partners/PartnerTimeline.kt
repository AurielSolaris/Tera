package tera.partners

import java.time.LocalDate
import java.time.temporal.ChronoUnit

internal fun adjacentPartner(ids: List<String>, current: String, step: Int): String? {
    if (ids.size < 2) return null
    val index = ids.indexOf(current)
    if (index < 0) return null
    return ids[Math.floorMod(index + step, ids.size)]
}

internal data class PartnerTimeline(
    val years: Int,
    val months: Int,
    val days: Int,
    val currentYearStart: LocalDate,
    val nextAnniversary: LocalDate,
    val monthFraction: Float,
)

internal fun partnerTimeline(since: LocalDate, today: LocalDate): PartnerTimeline? {
    if (today < since) return null
    val candidateYears = today.year - since.year
    val years = if (since.plusYears(candidateYears.toLong()) > today) candidateYears - 1 else candidateYears
    val start = since.plusYears(years.toLong())
    val next = since.plusYears(years.toLong() + 1)
    // Clipping leap-day anniversaries can make the last interval one day longer.
    fun boundary(month: Int) = if (month == 12) next else start.plusMonths(month.toLong())
    val months = (11 downTo 0).first { boundary(it) <= today }
    val days = ChronoUnit.DAYS.between(boundary(months), today).toInt()
    val monthLength = ChronoUnit.DAYS.between(boundary(months), boundary(months + 1))
    return PartnerTimeline(years, months, days, start, next, days.toFloat() / monthLength)
}
