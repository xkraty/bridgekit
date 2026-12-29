package dev.bridgekit

import kotlinx.serialization.Serializable
import java.net.URI

/**
 * A menu of tabs as Rails sends it ("tabs", docs/components/tabs.md), and
 * what going from one to another takes. Mirrored on iOS in TabsMenu.swift.
 */
@Serializable
internal data class TabsMenu(val name: String = "none", val tabs: List<Tab> = emptyList()) {
    @Serializable
    data class Tab(val title: String, val url: String, val androidIcon: String? = null)

    enum class Change {
        /** The same menu. */
        NONE,

        /** The same tabs under other titles or icons: they keep their pages. */
        RELABEL,

        /** Another menu: every tab starts afresh. */
        SWAP
    }

    /** The tab a page belongs to, and whether it is that tab's first page. */
    data class Start(val index: Int, val exact: Boolean)

    val isEmpty: Boolean get() = tabs.isEmpty()

    fun changeTo(next: TabsMenu): Change = when {
        // No tabs is one state, whatever it is called.
        isEmpty && next.isEmpty || this == next -> Change.NONE
        name == next.name && tabs.map { it.url } == next.tabs.map { it.url } -> Change.RELABEL
        else -> Change.SWAP
    }

    /**
     * The tab [page] belongs to: the one it is the first page of, else the
     * one with the longest path above it, else the first.
     */
    fun startFor(page: String): Start {
        val path = path(page)
        val exact = tabs.indexOfFirst { path(it.url) == path }
        if (exact >= 0) return Start(exact, exact = true)

        val above = tabs.indices.filter { path.startsWith(path(tabs[it].url) + "/") }.maxByOrNull { path(tabs[it].url).length }
        return Start(above ?: 0, exact = false)
    }

    companion object {
        const val LIMIT = 5

        /** Whether two addresses are one page, whatever their query. */
        fun same(one: String, other: String) = path(one) == path(other)

        /** Without the trailing slash, so the root is "". */
        private fun path(url: String) = TabsRequest.uri(url)?.path.orEmpty().removeSuffix("/")
    }
}

/** tabs' "set". */
@Serializable
internal data class TabsRequest(val name: String, val url: String, val tabs: List<TabsMenu.Tab> = emptyList()) {
    /**
     * The menu, or null when a tab is on another site than the page (its
     * pages would open outside the app) or there are too many.
     */
    val menu: TabsMenu?
        get() {
            val site = site(url)
            if (tabs.size > TabsMenu.LIMIT || site == null || tabs.any { site(it.url) != site }) return null
            return TabsMenu(name, tabs)
        }

    private fun site(url: String) = uri(url)?.let { uri -> uri.host?.let { "${uri.scheme}://$it:${uri.port}" } }

    companion object {
        fun decode(jsonData: String) = Messages.decode(serializer(), jsonData, "tabs")

        fun uri(url: String): URI? = try {
            URI(url)
        } catch (error: java.net.URISyntaxException) {
            null
        }
    }
}
