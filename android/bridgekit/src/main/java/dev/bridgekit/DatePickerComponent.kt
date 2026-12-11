package dev.bridgekit

import android.text.format.DateFormat
import android.util.Log
import com.google.android.material.datepicker.CalendarConstraints
import com.google.android.material.datepicker.CompositeDateValidator
import com.google.android.material.datepicker.DateValidatorPointBackward
import com.google.android.material.datepicker.DateValidatorPointForward
import com.google.android.material.datepicker.MaterialDatePicker
import com.google.android.material.timepicker.MaterialTimePicker
import com.google.android.material.timepicker.TimeFormat
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import kotlinx.serialization.Serializable

/**
 * The native half of "date-picker": a date, time or date-and-time field
 * opens Material's pickers, with a minute step and the field's min and
 * max. The web half is bridgekit--date-picker (put on an <input> by
 * Bridgekit::DatePicker.data); contract in docs/components/date-picker.md.
 *
 * Web → native:
 *   "pick"  { mode: "date" | "time" | "datetime", value?, min?, max?, minuteInterval, title?, clearable }
 * Native → web, the reply:
 *   { status: "picked" | "cancelled", value? }
 *
 * MaterialDatePicker (days outside min and max can't be picked), then for
 * "datetime" MaterialTimePicker; the time is rounded to the minute step and
 * kept between min and max. Material's pickers have no Clear button, so
 * Android never answers "cleared".
 */
class DatePickerComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    private var picking = false

    override fun onReceive(message: Message) {
        when (message.event) {
            "pick" -> Messages.decode(DatePickRequest.serializer(), message.jsonData, "date-picker")?.let { pick(it, message) }
            else -> Log.w(TAG, "Unknown date-picker event: ${message.event}")
        }
    }

    private fun pick(request: DatePickRequest, message: Message) {
        if (picking) return
        val fragment = bridgeDelegate.destination.fragment
        if (!fragment.isAdded || fragment.childFragmentManager.isStateSaved) return
        picking = true

        fun answer(value: String?) {
            picking = false
            val json = if (value == null) """{"status":"cancelled"}""" else """{"status":"picked","value":"$value"}"""
            replyWith(message.replacing(jsonData = json))
        }

        val current = DatePick.parse(request.value, request.mode)
        when (request.mode) {
            "time" -> pickTime(request, current?.toLocalTime() ?: LocalTime.now()) { time ->
                answer(time?.let { DatePick.finish(LocalDateTime.of(LocalDate.now(), it), request) })
            }
            else -> pickDate(request, current?.toLocalDate()) { date ->
                when {
                    date == null -> answer(null)
                    request.mode == "date" -> answer(DatePick.format(date.atStartOfDay(), "date"))
                    else -> pickTime(request, current?.toLocalTime() ?: LocalTime.now()) { time ->
                        answer(time?.let { DatePick.finish(LocalDateTime.of(date, it), request) })
                    }
                }
            }
        }
    }

    private fun pickDate(request: DatePickRequest, current: LocalDate?, done: (LocalDate?) -> Unit) {
        val min = DatePick.parse(request.min, request.mode)?.toLocalDate()
        val max = DatePick.parse(request.max, request.mode)?.toLocalDate()
        val validators = listOfNotNull(
            min?.let { DateValidatorPointForward.from(DatePick.utcMillis(it)) },
            max?.let { DateValidatorPointBackward.before(DatePick.utcMillis(it) + 1) }
        )
        val constraints = CalendarConstraints.Builder().apply {
            if (validators.isNotEmpty()) setValidator(CompositeDateValidator.allOf(validators))
            (current ?: min)?.let { setOpenAt(DatePick.utcMillis(it)) }
        }.build()
        val picker = MaterialDatePicker.Builder.datePicker()
            .apply { request.title?.let(::setTitleText) }
            .apply { current?.let { setSelection(DatePick.utcMillis(it)) } }
            .setCalendarConstraints(constraints)
            .build()
        var answered = false
        picker.addOnPositiveButtonClickListener { millis ->
            answered = true
            done(DatePick.fromUtcMillis(millis))
        }
        picker.addOnDismissListener { if (!answered) { answered = true; done(null) } }
        picker.show(bridgeDelegate.destination.fragment.childFragmentManager, "bridgekit-date-picker")
    }

    private fun pickTime(request: DatePickRequest, current: LocalTime, done: (LocalTime?) -> Unit) {
        val fragment = bridgeDelegate.destination.fragment
        val context = fragment.requireContext()
        val rounded = DatePick.round(current, request.minuteInterval)
        val picker = MaterialTimePicker.Builder()
            .setTimeFormat(if (DateFormat.is24HourFormat(context)) TimeFormat.CLOCK_24H else TimeFormat.CLOCK_12H)
            .setHour(rounded.hour)
            .setMinute(rounded.minute)
            .apply { request.title?.let(::setTitleText) }
            .build()
        var answered = false
        picker.addOnPositiveButtonClickListener {
            answered = true
            done(LocalTime.of(picker.hour, picker.minute))
        }
        picker.addOnDismissListener { if (!answered) { answered = true; done(null) } }
        if (fragment.childFragmentManager.isStateSaved) return done(null)
        picker.show(fragment.childFragmentManager, "bridgekit-time-picker")
    }
}

@Serializable
internal data class DatePickRequest(
    val mode: String = "date",
    val value: String? = null,
    val min: String? = null,
    val max: String? = null,
    val minuteInterval: Int = 1,
    val title: String? = null,
    val clearable: Boolean = false
)

/** The input's strings and Material's UTC days, apart so they can be tested on the JVM. */
internal object DatePick {
    private val DATE = DateTimeFormatter.ofPattern("yyyy-MM-dd")
    private val TIME = DateTimeFormatter.ofPattern("HH:mm")
    private val DATETIME = DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm")

    /** The input's value as a local date-time; a time alone is today's. */
    fun parse(value: String?, mode: String, today: LocalDate = LocalDate.now()): LocalDateTime? {
        if (value.isNullOrBlank()) return null
        return try {
            when (mode) {
                "time" -> LocalDateTime.of(today, LocalTime.parse(value))
                "datetime" -> LocalDateTime.parse(value)
                else -> LocalDate.parse(value).atStartOfDay()
            }
        } catch (error: java.time.format.DateTimeParseException) {
            null
        }
    }

    fun format(value: LocalDateTime, mode: String): String = when (mode) {
        "time" -> value.format(TIME)
        "datetime" -> value.format(DATETIME)
        else -> value.format(DATE)
    }

    /** A step Material's wheel can't take, applied after: to the nearest step. */
    fun round(time: LocalTime, minuteInterval: Int): LocalTime {
        val step = minuteInterval.takeIf { it in 1..30 && 60 % it == 0 } ?: 1
        val minutes = time.hour * 60 + time.minute
        val rounded = ((minutes + step / 2) / step * step) % (24 * 60)
        return LocalTime.of(rounded / 60, rounded % 60)
    }

    /** Rounded to the step, kept between min and max, as the input writes it. */
    fun finish(value: LocalDateTime, request: DatePickRequest): String {
        var result = LocalDateTime.of(value.toLocalDate(), round(value.toLocalTime(), request.minuteInterval))
        parse(request.min, request.mode, value.toLocalDate())?.let { if (result < it) result = it }
        parse(request.max, request.mode, value.toLocalDate())?.let { if (result > it) result = it }
        return format(result, request.mode)
    }

    fun utcMillis(date: LocalDate): Long = date.atStartOfDay().toInstant(ZoneOffset.UTC).toEpochMilli()

    fun fromUtcMillis(millis: Long): LocalDate = java.time.Instant.ofEpochMilli(millis).atZone(ZoneOffset.UTC).toLocalDate()
}
