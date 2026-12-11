package dev.bridgekit

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class CalendarEventTest {
    private fun request(start: String, end: String? = null, allDay: Boolean = false) =
        CalendarEventRequest("Haircut", start, end, allDay)

    @Test
    fun decodesAnEvent() {
        assertEquals(CalendarEventRequest("Haircut", "2026-12-11T15:30:00+01:00", location = "Via Roma 1"),
                     CalendarEventRequest.decode("""{"title":"Haircut","start":"2026-12-11T15:30:00+01:00","location":"Via Roma 1"}"""))
        assertNull(CalendarEventRequest.decode("""{"title":"Haircut"}"""))
    }

    @Test
    fun timesAreEpochMillisAndAnHourLongByDefault() {
        val begin = 1_796_999_400_000L // 2026-12-11T14:30:00Z
        assertEquals(CalendarTimes(begin, begin + 3_600_000), CalendarTimes.of(request("2026-12-11T15:30:00+01:00")))
        assertEquals(CalendarTimes(begin, begin + 1_800_000), CalendarTimes.of(request("2026-12-11T14:30:00Z", "2026-12-11T15:00:00Z")))
        // An end before the start is ignored.
        assertEquals(CalendarTimes(begin, begin + 3_600_000), CalendarTimes.of(request("2026-12-11T14:30:00Z", "2026-12-11T13:00:00Z")))
        assertNull(CalendarTimes.of(request("tomorrow")))
    }

    @Test
    fun allDayEventsRunFromUtcMidnightPastTheLastDay() {
        val day = 86_400_000L
        val dec24 = 1_798_070_400_000L // 2026-12-24T00:00:00Z
        assertEquals(CalendarTimes(dec24, dec24 + day), CalendarTimes.of(request("2026-12-24", allDay = true)))
        assertEquals(CalendarTimes(dec24, dec24 + 3 * day), CalendarTimes.of(request("2026-12-24", "2026-12-26", allDay = true)))
    }
}
