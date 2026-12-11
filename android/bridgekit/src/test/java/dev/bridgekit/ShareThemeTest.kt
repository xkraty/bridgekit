package dev.bridgekit

import androidx.appcompat.app.AppCompatDelegate
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ShareThemeTest {
    @Test
    fun decodesAShare() {
        assertEquals(ShareRequest("https://example.test/b/1", "#804F9F"),
                     ShareRequest.decode("""{"url":"https://example.test/b/1","color":"#804F9F"}"""))
        assertEquals(ShareRequest("https://example.test"), ShareRequest.decode("""{"url":"https://example.test"}"""))
        assertNull(ShareRequest.decode("""{"color":"#fff"}"""))
    }

    @Test
    fun themesAreLightDarkOrTheSystems() {
        assertEquals(AppCompatDelegate.MODE_NIGHT_NO, Theme.mode("light"))
        assertEquals(AppCompatDelegate.MODE_NIGHT_YES, Theme.mode("dark"))
        assertEquals(AppCompatDelegate.MODE_NIGHT_FOLLOW_SYSTEM, Theme.mode(""))
        assertEquals(AppCompatDelegate.MODE_NIGHT_FOLLOW_SYSTEM, ThemeRequest.decode("{}")?.theme.let(Theme::mode))
    }
}
