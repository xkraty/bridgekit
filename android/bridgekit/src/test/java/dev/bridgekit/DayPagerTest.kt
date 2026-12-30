package dev.bridgekit

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.time.LocalDate

class DayPagerTest {
    @Test
    fun readsADate() {
        assertEquals(LocalDate.of(2026, 12, 31), DayPagerDates.parse("2026-12-31"))
        assertNull(DayPagerDates.parse("2026-13-31"))
        assertNull(DayPagerDates.parse("today"))
    }

    @Test
    fun putsTheDateInTheAddress() {
        assertEquals(
            "https://example.test/days/2026-12-31?scope=team",
            DayPagerDates.url("https://example.test/days/{date}?scope=team", LocalDate.of(2026, 12, 31))
        )
    }
}
