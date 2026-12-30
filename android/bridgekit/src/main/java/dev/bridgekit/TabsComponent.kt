package dev.bridgekit

import android.util.Log
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination

/**
 * The native half of "tabs": the app's bottom navigation, or none, as Rails
 * says. The web half is bridgekit--tabs (rendered by Bridgekit::Tabs);
 * contract in docs/components/tabs.md.
 *
 * Web → native:
 *   "set"  { name, url, tabs: [{ title, url, androidIcon? }] }  no tabs: no
 *          bottom navigation. `url` is the page's own.
 * No reply.
 *
 * The work is [BridgekitTabs]', which the app's activity starts. In an
 * activity without one this does nothing.
 */
class TabsComponent(
    name: String,
    private val bridgeDelegate: BridgeDelegate<HotwireDestination>
) : BridgeComponent<HotwireDestination>(name, bridgeDelegate) {

    override fun onReceive(message: Message) {
        if (message.event != "set") {
            Log.w(TAG, "Unknown tabs event: ${message.event}")
            return
        }
        val request = TabsRequest.decode(message.jsonData) ?: return
        val menu = request.menu
        val tabs = bridgeDelegate.destination.fragment.activity?.let(BridgekitTabs::of)
        when {
            menu == null -> Log.w(TAG, "tabs: up to ${TabsMenu.LIMIT} tabs, all on the page's own site")
            tabs == null -> Log.w(TAG, "tabs: the activity has no BridgekitTabs")
            else -> tabs.set(menu, request.url, bridgeDelegate.destination)
        }
    }
}
