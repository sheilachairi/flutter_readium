package dk.nota.flutterreadium.models

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.readium.r2.shared.publication.Locator
import org.readium.r2.shared.util.Url
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * Mundibook ADR 0179. The page's first words are the position's text anchor: kotlin-toolkit goes back
 * to a locator by its quote. If this parsing drops it, the position goes back by its progression again,
 * a page off on another device, and nothing says so.
 */
@RunWith(RobolectricTestRunner::class)
@Config(manifest = Config.NONE, sdk = [28])
internal class PageInformationTest {
    private val href = Url("OEBPS/c1.xhtml")!!

    @Test
    fun theTextAnchorBecomesTheLocatorText() {
        val info =
            PageInformation.fromJson(
                """{"cssSelector":"#p12","textAnchor":{"before":"el mar. ","highlight":"Las olas rompían","after":" contra las rocas"}}""",
                href,
            )

        assertEquals(Locator.Text(before = "el mar. ", highlight = "Las olas rompían", after = " contra las rocas"), info.textAnchor)
    }

    @Test
    fun aQuoteWithoutItsHighlightIsNoAnchor() {
        val empty = PageInformation.fromJson("""{"textAnchor":{"before":"a","highlight":"","after":"b"}}""", href)
        val missing = PageInformation.fromJson("""{"cssSelector":"#p12"}""", href)

        assertNull(empty.textAnchor)
        assertNull(missing.textAnchor)
    }
}
