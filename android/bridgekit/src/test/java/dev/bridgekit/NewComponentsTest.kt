package dev.bridgekit

import com.google.mlkit.vision.barcode.common.Barcode
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime

class ScanTest {
    @Test
    fun noFormatsReadsEverything() {
        assertEquals(listOf(Barcode.FORMAT_ALL_FORMATS), Scan.formats(listOf("vhs")))
        assertTrue(Scan.formats(emptyList()).containsAll(listOf(Barcode.FORMAT_QR_CODE, Barcode.FORMAT_UPC_A)))
    }

    @Test
    fun ean13AlsoReadsUpcA() {
        assertEquals(listOf(Barcode.FORMAT_QR_CODE, Barcode.FORMAT_EAN_13, Barcode.FORMAT_UPC_A), Scan.formats(listOf("ean13", "qr")))
    }

    @Test
    fun upcAIsReportedAsIosReadsIt() {
        assertEquals(Scan.Reply("scanned", "0012345678905", "ean13"), Scan.reply("012345678905", Barcode.FORMAT_UPC_A))
        assertEquals(Scan.Reply("scanned", "TICKET-1", "qr"), Scan.reply("TICKET-1", Barcode.FORMAT_QR_CODE))
        assertEquals(Scan.Reply("unavailable"), Scan.reply(null, Barcode.FORMAT_QR_CODE))
    }

    @Test
    fun theReplyLeavesOutWhatItLacks() {
        assertEquals("""{"status":"cancelled"}""", Scan.Reply("cancelled").toJson())
    }

    private fun request(json: String) = Messages.json.decodeFromString(ScanRequest.serializer(), json)

    @Test
    fun theViewfinderIsOnUnlessThePageTurnsItOff() {
        assertEquals(Scan.ViewfinderOptions(), request("""{"formats":["qr"]}""").viewfinderOptions())
        assertNull(request("""{"formats":[],"viewfinder":false}""").viewfinderOptions())
        assertEquals(
            Scan.ViewfinderOptions(aspect = 1.5, color = "#34c759", hint = "Aim"),
            request("""{"viewfinder":{"aspect":1.5,"color":"#34c759","hint":"Aim","shape":"star"}}""").viewfinderOptions()
        )
    }

    @Test
    fun theViewfinderOptionsAreClampedAndColoursChecked() {
        val options = Scan.ViewfinderOptions(radius = 99.0, dim = -1.0, color = "#0f0")
        assertEquals(40f, options.cornerRadius)
        assertEquals(0f, options.dimAlpha)
        assertEquals(0xFF00FF00.toInt(), options.strokeColor)
        assertEquals(-1, Scan.ViewfinderOptions(color = "green").strokeColor)
        assertEquals(-1, Scan.ViewfinderOptions(color = "#00ff0080").strokeColor)
        assertNull(Scan.ViewfinderOptions(hint = "  ").hintText)
    }

    @Test
    fun barcodesOnlyGetAWideFrame() {
        assertTrue(Scan.isLinearOnly(listOf("ean13", "code128")))
        assertFalse(Scan.isLinearOnly(listOf("ean13", "qr")))
        assertFalse(Scan.isLinearOnly(emptyList()))
    }

    @Test
    fun theFrameIsCentredALittleHigh() {
        val square = Scan.viewfinderFrame(400f, 800f, wide = false)
        assertEquals(Scan.Frame(70f, 230f, 260f, 260f), square)
        val wide = Scan.viewfinderFrame(400f, 800f, wide = true)
        assertEquals(Scan.Frame(32f, 276f, 336f, 168f), wide)
        // Never wider than the screen less 32 a side, whatever the page asks.
        assertEquals(256f, Scan.viewfinderFrame(320f, 800f, wide = false, preferredWidth = 400.0).width)
        assertTrue(Scan.Frame(0f, 0f, 10f, 10f).contains(5f, 5f))
        assertFalse(Scan.Frame(0f, 0f, 10f, 10f).contains(11f, 5f))
    }
}

class SignInTest {
    @Test
    fun aTokenIsASignIn() {
        assertEquals(
            """{"status":"signed-in","provider":"google","idToken":"eyJ","nonce":"n-1","email":"rita@example.com","givenName":"Rita"}""",
            SignIn.reply("eyJ", "rita@example.com", " Rita ", " ", "n-1").toJson()
        )
        assertEquals("failed", SignIn.reply(null, null, null, null, null).status)
    }
}

class VerifyTest {
    @Test
    fun strongBiometricsWithTheScreenLockFromAndroid11() {
        assertEquals(androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_STRONG or
                     androidx.biometric.BiometricManager.Authenticators.DEVICE_CREDENTIAL, Verify.authenticators(30))
        assertEquals(androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_WEAK or
                     androidx.biometric.BiometricManager.Authenticators.DEVICE_CREDENTIAL, Verify.authenticators(29))
    }

    @Test
    fun readsThePromptsErrors() {
        assertEquals("cancelled", Verify.status(androidx.biometric.BiometricPrompt.ERROR_USER_CANCELED))
        assertEquals("unavailable", Verify.status(androidx.biometric.BiometricPrompt.ERROR_NO_DEVICE_CREDENTIAL))
        assertEquals("failed", Verify.status(androidx.biometric.BiometricPrompt.ERROR_LOCKOUT))
        assertEquals("Delete", Verify.reason(" Delete ", "x"))
        assertEquals("x", Verify.reason(" ", "x"))
    }
}

class DatePickTest {
    private val today = LocalDate.of(2026, 12, 11)

    @Test
    fun readsAndWritesTheInputsFormats() {
        val value = DatePick.parse("2026-12-11T09:15", "datetime")!!
        assertEquals("2026-12-11T09:15", DatePick.format(value, "datetime"))
        assertEquals("2026-12-11", DatePick.format(DatePick.parse("2026-12-11", "date")!!, "date"))
        assertEquals(LocalDateTime.of(today, LocalTime.of(18, 30)), DatePick.parse("18:30", "time", today))
        assertNull(DatePick.parse("11/12/2026", "date"))
    }

    @Test
    fun roundsToTheStep() {
        assertEquals(LocalTime.of(9, 15), DatePick.round(LocalTime.of(9, 22), 15))
        assertEquals(LocalTime.of(9, 30), DatePick.round(LocalTime.of(9, 23), 15))
        assertEquals(LocalTime.of(0, 0), DatePick.round(LocalTime.of(23, 55), 15))
        assertEquals(LocalTime.of(9, 23), DatePick.round(LocalTime.of(9, 23), 7))
    }

    @Test
    fun staysBetweenMinAndMax() {
        val request = DatePickRequest(mode = "datetime", min = "2026-12-11T09:00", max = "2026-12-11T18:00", minuteInterval = 30)
        assertEquals("2026-12-11T09:00", DatePick.finish(LocalDateTime.of(today, LocalTime.of(7, 10)), request))
        assertEquals("2026-12-11T12:30", DatePick.finish(LocalDateTime.of(today, LocalTime.of(12, 20)), request))
        assertEquals("2026-12-11T18:00", DatePick.finish(LocalDateTime.of(today, LocalTime.of(21, 0)), request))
    }

    @Test
    fun materialsDaysAreUtc() {
        assertEquals(today, DatePick.fromUtcMillis(DatePick.utcMillis(today)))
    }
}

class NewContactTest {
    @Test
    fun fillsTheInsertIntent() {
        val extras = NewContact.extras(NewContactRequest(
            givenName = "Rita", familyName = "Pérez", organization = " ", phones = listOf("600", "", "601", "602", "603"),
            emails = listOf("rita@example.com"), url = "https://rita.example", note = "VIP",
            address = NewContactRequest.Address(street = "Calle Mayor 1", city = "Las Palmas", postalCode = "35001")
        )).toMap()

        assertEquals("Rita Pérez", extras["name"])
        assertFalse(extras.containsKey("company"))
        assertEquals("600", extras["phone"])
        assertEquals("601", extras["secondary_phone"])
        assertEquals("602", extras["tertiary_phone"])
        assertEquals("rita@example.com", extras["email"])
        assertEquals("Calle Mayor 1\n35001 Las Palmas", extras["postal"])
        assertEquals("VIP\nhttps://rita.example", extras["notes"])
    }
}

class DocumentScanTest {
    private val encode: (ByteArray) -> String = { String(it) }

    @Test
    fun aPdfIsOneFile() {
        val reply = DocumentScan.reply(listOf("%PDF".toByteArray()), DocumentScanRequest("pdf", "receipt"), 3, encode)
        assertEquals(listOf(DocumentScan.File("receipt.pdf", "application/pdf", "%PDF")), reply.files)
        assertEquals(3, reply.pages)
    }

    @Test
    fun jpegsAreOneFileAPageNamedAsOnIos() {
        val reply = DocumentScan.reply(listOf("a".toByteArray(), null, "b".toByteArray()), DocumentScanRequest("jpeg", " "), 3, encode)
        assertEquals(listOf("scan-1.jpg", "scan-2.jpg"), reply.files?.map { it.name })
        assertEquals("unavailable", DocumentScan.reply(listOf(null), DocumentScanRequest(), 1, encode).status)
    }
}

class LocateTest {
    @Test
    fun asksForFineWithCoarseOrCoarseAlone() {
        assertEquals(listOf("android.permission.ACCESS_FINE_LOCATION", "android.permission.ACCESS_COARSE_LOCATION"), Locate.permissions(true))
        assertEquals(listOf("android.permission.ACCESS_COARSE_LOCATION"), Locate.permissions(false))
    }

    @Test
    fun picksTheFusedProviderThenGpsThenNetwork() {
        assertEquals("fused", Locate.provider(31, true) { true })
        assertEquals("gps", Locate.provider(30, true) { true })
        assertEquals("network", Locate.provider(30, false) { true })
        assertEquals("network", Locate.provider(31, true) { it == "network" })
        assertNull(Locate.provider(31, true) { false })
    }

    @Test
    fun theReplyLeavesOutWhatItLacks() {
        assertEquals("""{"status":"denied"}""", Locate.Reply("denied").toJson())
    }
}

class MapsTest {
    @Test
    fun aPlaceIsAGeoUri() {
        assertEquals("geo:28.1235,-15.4363?q=28.1235,-15.4363(Salon+Rita)",
                     Maps.uri(MapsPlace(latitude = 28.1235, longitude = -15.4363, name = "Salon Rita")))
        assertEquals("geo:0,0?q=Salon%2C+Calle+Mayor+1", Maps.uri(MapsPlace(address = "Calle Mayor 1", name = "Salon")))
    }

    @Test
    fun directionsAreGoogleMapsUniversalUrl() {
        assertEquals("https://www.google.com/maps/dir/?api=1&destination=Calle+Mayor+1",
                     Maps.uri(MapsPlace(address = "Calle Mayor 1", directions = true)))
        assertFalse(MapsPlace(name = "Nowhere").isValid)
    }
}

class PreviewTest {
    @Test
    fun namesTheFileSafely() {
        assertEquals("ticket-42.pdf", Preview.filename("ticket-42.pdf", "download.pdf"))
        assertEquals("invoice.pdf", Preview.filename(" ", "invoice.pdf"))
        assertEquals("-..-etc-passwd", Preview.filename(null, "../../etc/passwd"))
        assertEquals("file", Preview.filename(null, ""))
    }

    @Test
    fun aGenericTypeGivesWayToTheExtension() {
        assertEquals("application/pdf", Preview.mimeType("application/pdf", "x.bin") { null })
        assertEquals("application/pdf", Preview.mimeType("application/octet-stream", "x.PDF") { if (it == "pdf") "application/pdf" else null })
        assertEquals("application/octet-stream", Preview.mimeType(null, "x") { null })
    }
}

class ShortcutsTest {
    @Test
    fun keepsFourWebShortcuts() {
        val items = listOf(
            ShortcutsRequest.Item("A", "https://app.test/a"), ShortcutsRequest.Item(" ", "https://app.test/x"),
            ShortcutsRequest.Item("B", "javascript:alert(1)"), ShortcutsRequest.Item("C", "https://app.test/c"),
            ShortcutsRequest.Item("D", "https://app.test/d"), ShortcutsRequest.Item("E", "https://app.test/e"),
            ShortcutsRequest.Item("F", "https://app.test/f")
        )
        assertEquals(listOf("A", "C", "D", "E"), Shortcuts.valid(items).map { it.title })
    }
}

class SearchTest {
    @Test
    fun repliesWithTheQueryAndSubmitOnlyWhenSubmitted() {
        assertEquals("""{"query":"rit"}""", Search.reply("rit", submit = false))
        assertEquals("""{"query":"rita","submit":true}""", Search.reply("rita", submit = true))
    }
}
