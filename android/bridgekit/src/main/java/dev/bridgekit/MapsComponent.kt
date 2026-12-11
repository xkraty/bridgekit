package dev.bridgekit

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.util.Log
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination
import kotlinx.serialization.Serializable
import java.net.URLEncoder

/**
 * The native half of "maps": a place opens in the person's maps app. The
 * web half is bridgekit--maps (rendered by Bridgekit::MapsLink); contract
 * in docs/components/maps.md.
 *
 * Web → native:
 *   "open"  { address?, latitude?, longitude?, name?, directions? }
 * No reply.
 *
 * A place is a geo: URI, which every maps app (Google Maps, Waze, Organic
 * Maps…) offers to open, through the system's chooser when there are
 * several. Directions are Google Maps' universal URL, which opens its app
 * or, without it, the browser.
 */
class MapsComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    override fun onReceive(message: Message) {
        when (message.event) {
            "open" -> Messages.decode(MapsPlace.serializer(), message.jsonData, "maps")?.takeIf { it.isValid }?.let(::open)
            else -> Log.w(TAG, "Unknown maps event: ${message.event}")
        }
    }

    private fun open(place: MapsPlace) {
        val activity = bridgeDelegate.destination.fragment.activity ?: return
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(Maps.uri(place)))
        try {
            activity.startActivity(if (place.directions) intent else Intent.createChooser(intent, activity.getString(R.string.bridgekit_open_in_maps)))
        } catch (error: ActivityNotFoundException) {
            Log.w(TAG, "maps: nothing opens ${intent.data}", error)
        }
    }
}

@Serializable
internal data class MapsPlace(
    val address: String? = null,
    val latitude: Double? = null,
    val longitude: Double? = null,
    val name: String? = null,
    val directions: Boolean = false
) {
    val coordinate: String? get() = if (latitude != null && longitude != null) "$latitude,$longitude" else null
    val isValid: Boolean get() = coordinate != null || !address.isNullOrBlank()
}

internal object Maps {
    fun uri(place: MapsPlace): String {
        fun encode(value: String) = URLEncoder.encode(value, "UTF-8")
        val search = listOfNotNull(place.name, place.address).filter { it.isNotBlank() }.joinToString(", ")
        if (place.directions) {
            return "https://www.google.com/maps/dir/?api=1&destination=${encode(place.coordinate ?: place.address.orEmpty())}"
        }
        val coordinate = place.coordinate
        return if (coordinate != null) {
            val label = place.name?.takeIf { it.isNotBlank() }?.let { "(${encode(it)})" }.orEmpty()
            "geo:$coordinate?q=$coordinate$label"
        } else {
            "geo:0,0?q=${encode(search)}"
        }
    }
}
