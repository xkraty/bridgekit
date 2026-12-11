package dev.bridgekit

import org.junit.Assert.assertEquals
import org.junit.Test

class PermissionsTest {
    private fun read(declared: Boolean = true, granted: Boolean = false, rationale: Boolean = false) =
        Permissions.Read(declared, granted, rationale)

    @Test
    fun aPermissionIsGrantedDeniedOrNeverAsked() {
        assertEquals("granted", Permissions.status(read(granted = true)))
        assertEquals("denied", Permissions.status(read(rationale = true)))
        assertEquals("denied", Permissions.status(read(declared = false)))
        assertEquals("undetermined", Permissions.status(read()))
    }

    @Test
    fun aPromptShownOnceMakesNoRationaleADenial() {
        // "Don't ask again": no rationale, not granted, but asked before.
        assertEquals("denied", Permissions.status(Permissions.Read(declared = true, granted = false, rationale = false, asked = true)))
        assertEquals("granted", Permissions.status(Permissions.Read(declared = true, granted = true, rationale = false, asked = true)))
    }

    @Test
    fun coarseLocationAloneIsLimited() {
        assertEquals("granted", Permissions.location(fine = read(granted = true), coarse = read(granted = true)))
        assertEquals("limited", Permissions.location(fine = read(), coarse = read(granted = true)))
        assertEquals("denied", Permissions.location(fine = read(rationale = true), coarse = read()))
        assertEquals("undetermined", Permissions.location(fine = read(), coarse = read()))
    }

    @Test
    fun theStatusIsCamelCaseJson() {
        assertEquals("""{"notifications":"granted","contacts":"limited","camera":"denied","location":"undetermined"}""",
                     Permissions.Status("granted", "limited", "denied", "undetermined").toJson())
    }
}
