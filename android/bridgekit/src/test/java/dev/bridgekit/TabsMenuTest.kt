package dev.bridgekit

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class TabsMenuTest {
    private fun url(path: String) = "https://example.test$path"

    private fun menu(name: String, vararg paths: String) =
        TabsMenu(name, paths.map { TabsMenu.Tab("Tab $it", url(it), "star") })

    @Test
    fun onlyAnotherNameOrAddressStartsTheTabsAfresh() {
        val main = menu("main", "/agenda", "/settings")
        assertEquals(TabsMenu.Change.NONE, main.changeTo(menu("main", "/agenda", "/settings")))
        assertEquals(TabsMenu.Change.SWAP, main.changeTo(menu("admin", "/agenda", "/settings")))
        assertEquals(TabsMenu.Change.SWAP, main.changeTo(menu("main", "/agenda")))
        assertEquals(TabsMenu.Change.SWAP, main.changeTo(TabsMenu()))
        assertEquals(TabsMenu.Change.SWAP, TabsMenu().changeTo(main))
        assertEquals(TabsMenu.Change.NONE, TabsMenu().changeTo(menu("landing")))
        assertEquals(TabsMenu.Change.RELABEL, main.changeTo(main.copy(tabs = main.tabs.map { it.copy(title = "Otra") })))
    }

    @Test
    fun aPageStartsInItsOwnTab() {
        val main = menu("main", "/", "/agenda", "/agenda/team")
        assertEquals(TabsMenu.Start(0, true), main.startFor(url("/")))
        assertEquals(TabsMenu.Start(1, true), main.startFor(url("/agenda/?day=2")))
        assertEquals(TabsMenu.Start(1, false), main.startFor(url("/agenda/2026-12-29")))
        assertEquals(TabsMenu.Start(2, false), main.startFor(url("/agenda/team/1")))
        assertEquals(TabsMenu.Start(0, false), main.startFor(url("/agendas")))
        assertEquals(TabsMenu.Start(0, false), menu("main", "/agenda", "/settings").startFor(url("/people/1")))
    }

    @Test
    fun aPageIsTheSameWhateverItsQuery() {
        assertEquals(true, TabsMenu.same(url("/session/new?from=/agenda"), url("/session/new/")))
        assertEquals(false, TabsMenu.same(url("/session/new"), url("/session")))
    }

    @Test
    fun tabsStayOnThePagesSite() {
        val tab = """{"title":"A","url":"https://example.test/a","iosIcon":"star","androidIcon":"star"}"""
        assertEquals(
            TabsMenu("main", listOf(TabsMenu.Tab("A", url("/a"), "star"))),
            TabsRequest.decode("""{"name":"main","url":"https://example.test/b","tabs":[$tab]}""")?.menu
        )
        assertNull(TabsRequest.decode("""{"name":"main","url":"https://other.test/b","tabs":[$tab]}""")?.menu)
        assertNull(TabsRequest.decode("""{"name":"main","url":"https://example.test/b","tabs":[${List(6) { tab }.joinToString()}]}""")?.menu)
        assertEquals(true, TabsRequest.decode("""{"name":"none","url":"https://example.test/b","tabs":[]}""")?.menu?.isEmpty)
    }

    @Test
    fun theAppsIconWinsOverBridgekits() {
        assertEquals(
            listOf("house_fill" to null, "bridgekit_tab_house" to null, "house_fill" to "android"),
            TabIcons.names("house_fill")
        )
    }
}
