package dk.nota.flutterreadium

import dk.nota.flutterreadium.fragments.isAtPublicationBoundary
import dk.nota.flutterreadium.fragments.locatorPageNumber
import dk.nota.flutterreadium.fragments.logicalPageIndex
import dk.nota.flutterreadium.fragments.relaysOut
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.readium.r2.navigator.preferences.ColumnCount

internal class PublicationBoundaryTest {
    @Test
    fun backward_isBoundaryOnlyOnFirstPageOfFirstResource() {
        assertTrue(isAtPublicationBoundary(false, 0, 3, 0, 4))
        assertFalse(isAtPublicationBoundary(false, 0, 3, 1, 4))
        assertFalse(isAtPublicationBoundary(false, 1, 3, 0, 4))
    }

    @Test
    fun forward_isBoundaryOnlyOnLastPageOfLastResource() {
        assertTrue(isAtPublicationBoundary(true, 2, 3, 3, 4))
        assertFalse(isAtPublicationBoundary(true, 2, 3, 2, 4))
        assertFalse(isAtPublicationBoundary(true, 1, 3, 3, 4))
    }

    @Test
    fun singlePageSingleResource_isBothBoundaries() {
        assertTrue(isAtPublicationBoundary(false, 0, 1, 0, 1))
        assertTrue(isAtPublicationBoundary(true, 0, 1, 0, 1))
    }

    @Test
    fun unknownPageCount_isNeverBoundary() {
        assertFalse(isAtPublicationBoundary(false, 0, 1, 0, 0))
        assertFalse(isAtPublicationBoundary(true, 0, 1, 0, 0))
    }

    @Test
    fun logicalPageIndex_mirrorsOnlyInRtl() {
        assertEquals(0, logicalPageIndex(0, 4, rtl = false))
        assertEquals(3, logicalPageIndex(0, 4, rtl = true))
        assertEquals(0, logicalPageIndex(3, 4, rtl = true))
        assertEquals(2, logicalPageIndex(2, 0, rtl = true))
    }

    @Test
    fun rtl_physicalLastPageIsTheBeginningOfTheResource() {
        // First resource, physical page 3 of 4: the logical first page, so backward is a no-op.
        assertTrue(isAtPublicationBoundary(false, 0, 3, logicalPageIndex(3, 4, true), 4))
        assertFalse(isAtPublicationBoundary(true, 0, 3, logicalPageIndex(3, 4, true), 4))
        // Last resource, physical page 0 of 4: the logical last page, so forward is a no-op.
        assertTrue(isAtPublicationBoundary(true, 2, 3, logicalPageIndex(0, 4, true), 4))
        assertFalse(isAtPublicationBoundary(false, 2, 3, logicalPageIndex(0, 4, true), 4))
    }

    // Mundibook ADR 0184: the reader took the toolkit's 0-based page as 1-based, so the last page of
    // a resource read as the one before it and a turn there never said it was the end of the book.
    @Test
    fun locatorPageNumber_countsFromOneLikeTheHelperScript() {
        assertEquals(1, locatorPageNumber(0, 2, rtl = false))
        assertEquals(2, locatorPageNumber(1, 2, rtl = false))
        assertEquals(1, locatorPageNumber(0, 1, rtl = false))
    }

    @Test
    fun locatorPageNumber_isTheLogicalPageInRtl() {
        assertEquals(2, locatorPageNumber(0, 2, rtl = true))
        assertEquals(1, locatorPageNumber(1, 2, rtl = true))
    }

    // Mundibook ADR 0184: the toolkit reports no page after a change of CSS, so the cached last page
    // has to outlive a theme, which cannot move it, and nothing else, which can.
    @Test
    fun relaysOut_isFalseOnlyForAChangeOfColours() {
        val light = FlutterEpubPreferences(backgroundColor = "#FFFFFF", textColor = "#000000", fontSize = 1.0)
        assertFalse(relaysOut(light, light.copy(backgroundColor = "#F4ECD8", textColor = "#5B4636")))
        assertTrue(relaysOut(light, light.copy(fontSize = 1.5)))
        assertTrue(relaysOut(light, light.copy(pageMargins = 2.0)))
        assertTrue(relaysOut(light, light.copy(columnCount = ColumnCount.TWO)))
        assertTrue(relaysOut(null, light))
    }
}
