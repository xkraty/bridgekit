package dev.bridgekit

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Where menu's anchor, the nav buttons and the FAB go. */
class LayoutTest {
    @Test
    fun theMenuAnchorSitsOverTheElementInPx() {
        val frame = MenuFrame.of(MenuRequest.Box(300f, 120.5f, 44f, 32f), density = 3f, offsetX = 0, offsetY = 12)

        assertEquals(MenuFrame(left = 900, top = 374, width = 132, height = 96), frame)
    }

    @Test
    fun anEmptyRectStillGivesTheMenuAPixel() {
        assertEquals(MenuFrame(0, 0, 1, 1), MenuFrame.of(MenuRequest.Box(), density = 2f))
    }

    private val cancel = NavButtons.Button("Cancel", side = "left")
    private val back = NavButtons.Button("Close", androidIcon = "close", side = "left")
    private val save = NavButtons.Button("Save")
    private val add = NavButtons.Button("New", androidIcon = "add")

    @Test
    fun aLeftMenuButtonNeverTakesTheNavigationSlot() {
        val filter = NavButtons.Button("Filter", androidIcon = "filter_list", side = "left",
            items = listOf(NavButtons.MenuItem("Today")))
        val placement = NavButtonPlacement.of(listOf(filter, save), hasUpArrow = false) { it.androidIcon != null }

        assertNull(placement.navigation)
        assertEquals(listOf(0, 1), placement.menu)
    }

    @Test
    fun onARootScreenALeftIconButtonTakesTheNavigationSlot() {
        val placement = NavButtonPlacement.of(listOf(back, save, add), hasUpArrow = false) { it.androidIcon != null }

        assertEquals(0, placement.navigation)
        assertEquals(listOf(1, 2), placement.menu)
    }

    @Test
    fun underAnUpArrowLeftButtonsJoinTheMenuFirst() {
        val placement = NavButtonPlacement.of(listOf(save, back, add), hasUpArrow = true) { it.androidIcon != null }

        assertNull(placement.navigation)
        assertEquals(listOf(1, 0, 2), placement.menu)
    }

    @Test
    fun aLeftTextButtonNeverTakesTheNavigationSlot() {
        val placement = NavButtonPlacement.of(listOf(cancel, save), hasUpArrow = false) { it.androidIcon != null }

        assertNull(placement.navigation)
        assertEquals(listOf(0, 1), placement.menu)
    }

    @Test
    fun theFabClearsOnlyTheNavigationBarItOverlaps() {
        // The screen reaches the bottom of the window: the whole bar.
        assertEquals(48, FabInsets.overlap(48, hostBottom = 2400, windowHeight = 2400))
        // A bottom navigation sits between them: nothing.
        assertEquals(0, FabInsets.overlap(48, hostBottom = 2200, windowHeight = 2400))
    }

    @Test
    fun theLogoIs30dpTallAndAsWideAsItsAspectUpTo200() {
        assertEquals(LogoSize(270, 90), LogoSize.of(120, 40, heightPx = 90, maxWidthPx = 600))
        assertEquals(LogoSize(600, 90), LogoSize.of(4000, 40, heightPx = 90, maxWidthPx = 600))
        assertEquals(LogoSize(90, 90), LogoSize.of(0, 0, heightPx = 90, maxWidthPx = 600))
    }

    @Test
    fun theReviewIsAskedOncePerLaunch() {
        ReviewGate.reset()

        assertTrue(ReviewGate.take())
        assertFalse(ReviewGate.take())
        ReviewGate.reset()
    }
}
