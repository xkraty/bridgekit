package dev.bridgekit

import android.content.ActivityNotFoundException
import android.content.Intent
import android.provider.CalendarContract
import android.util.Log
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlinx.serialization.Serializable
import java.time.LocalDate
import java.time.OffsetDateTime
import java.time.ZoneOffset
import java.time.format.DateTimeParseException

/**
 * The native half of "calendar-event": adds an event to the phone's calendar
 * through the calendar app's own editor, prefilled from the page. The web
 * half is bridgekit--calendar-event (rendered by Bridgekit::CalendarEvent);
 * contract in docs/components/calendar-event.md.
 *
 * Web → native:
 *   "add"  { title, start, end?, allDay?, location?, notes?, url? }
 * Native → web, as the reply to "add":
 *   { status: "opened" | "unavailable" | "cancelled" }
 *
 * Intent.ACTION_INSERT on CalendarContract.Events: no permission, and the
 * person saves or discards in the calendar app, which tells the app nothing
 * back, so the reply is "opened". "unavailable" when no app takes the
 * intent, "cancelled" for an event without a readable start.
 */
class CalendarEventComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    override fun onReceive(message: Message) {
        when (message.event) {
            "add" -> add(message)
            else -> Log.w(TAG, "Unknown calendar-event event: ${message.event}")
        }
    }

    private fun add(message: Message) {
        val request = CalendarEventRequest.decode(message.jsonData)
        val times = request?.let(CalendarTimes::of)
        val activity = bridgeDelegate.destination.fragment.activity
        val status = when {
            request == null || times == null || activity == null -> "cancelled"
            else -> try {
                activity.startActivity(insert(request, times))
                "opened"
            } catch (error: ActivityNotFoundException) {
                Log.w(TAG, "calendar-event: no calendar app takes ACTION_INSERT", error)
                "unavailable"
            }
        }
        replyWith(message.replacing(jsonData = """{"status":"$status"}"""))
    }

    private fun insert(request: CalendarEventRequest, times: CalendarTimes): Intent =
        Intent(Intent.ACTION_INSERT).setData(CalendarContract.Events.CONTENT_URI).apply {
            putExtra(CalendarContract.Events.TITLE, request.title)
            putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, times.begin)
            putExtra(CalendarContract.EXTRA_EVENT_END_TIME, times.end)
            putExtra(CalendarContract.EXTRA_EVENT_ALL_DAY, request.allDay)
            request.location?.let { putExtra(CalendarContract.Events.EVENT_LOCATION, it) }
            listOfNotNull(request.notes, request.url).joinToString("\n\n").takeIf { it.isNotEmpty() }
                ?.let { putExtra(CalendarContract.Events.DESCRIPTION, it) }
        }
}

@Serializable
internal data class CalendarEventRequest(
    val title: String,
    val start: String,
    val end: String? = null,
    val allDay: Boolean = false,
    val location: String? = null,
    val notes: String? = null,
    val url: String? = null
) {
    companion object {
        fun decode(jsonData: String) = Messages.decode(serializer(), jsonData, "calendar-event")
    }
}

/**
 * Begin and end in epoch ms, the end at least the begin. Times are ISO 8601
 * with an offset; an all-day event's are dates, at UTC midnight as the
 * calendar provider stores all-day events, the end one day past the last
 * day. A missing or unreadable end is an hour after the begin (the same
 * day for an all-day event).
 */
internal data class CalendarTimes(val begin: Long, val end: Long) {
    companion object {
        private const val HOUR = 3_600_000L

        fun of(request: CalendarEventRequest): CalendarTimes? {
            if (request.allDay) {
                val first = date(request.start) ?: return null
                val last = request.end?.let(::date)?.takeIf { !it.isBefore(first) } ?: first
                return CalendarTimes(midnight(first), midnight(last.plusDays(1)))
            }
            val begin = time(request.start) ?: return null
            val end = request.end?.let(::time)?.takeIf { it >= begin } ?: (begin + HOUR)
            return CalendarTimes(begin, end)
        }

        private fun date(value: String): LocalDate? = try {
            LocalDate.parse(value.take(10))
        } catch (error: DateTimeParseException) {
            null
        }

        private fun time(value: String): Long? = try {
            OffsetDateTime.parse(value).toInstant().toEpochMilli()
        } catch (error: DateTimeParseException) {
            null
        }

        private fun midnight(date: LocalDate) = date.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli()
    }
}
