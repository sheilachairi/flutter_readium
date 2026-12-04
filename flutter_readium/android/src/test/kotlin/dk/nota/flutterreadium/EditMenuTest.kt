package dk.nota.flutterreadium

import org.junit.Assert.assertEquals
import org.junit.Test

/** Mundibook ADR 0183: the selection menu, one level at a time, and what each entry reads. */
internal class EditMenuTest {
    private val yellow = SelectionActionConfig(id = "yellow", title = "Amarillo", color = 0xFFF5C84C.toInt())
    private val root =
        listOf(
            SelectionActionConfig(id = "underline", title = "Subrayar", children = listOf(yellow, SelectionActionConfig("line", "Línea"))),
            SelectionActionConfig(id = "note", title = "Nota"),
        )

    private fun item(index: Int) = EditMenu.ITEM_ID_OFFSET + index

    @Test
    fun `an entry with children opens them in the same menu, and a child is the choice`() {
        val menu = EditMenu { root }

        assertEquals(EditMenu.Tap.Opened, menu.tap(item(0)))
        assertEquals(listOf("yellow", "line"), menu.entries.map { it.id })
        assertEquals(EditMenu.Tap.Chosen("yellow"), menu.tap(item(0)))
    }

    @Test
    fun `a new menu starts at the first level`() {
        val menu = EditMenu { root }
        menu.tap(item(0))

        menu.reset()

        assertEquals(listOf("underline", "note"), menu.entries.map { it.id })
    }

    // The selection's root is read each time: the colour in use changes while the reader is open.
    @Test
    fun `the first level is what Dart configured last`() {
        var configured = root
        val menu = EditMenu { configured }

        configured = listOf(SelectionActionConfig("copy", "Copiar"))

        assertEquals(EditMenu.Tap.Chosen("copy"), menu.tap(item(0)))
    }

    @Test
    fun `an item that is not ours is left to the system`() {
        val menu = EditMenu { root }

        assertEquals(EditMenu.Tap.Ignored, menu.tap(android.R.id.copy))
        assertEquals(EditMenu.Tap.Ignored, menu.tap(item(2)))
    }

    @Test
    fun `a colour or a symbol is an icon in place of the title, and a checked entry without one is ticked`() {
        val underline = SelectionActionConfig("style", "Subrayado", symbol = SelectionSymbol.UNDERLINE, checked = true)

        assertEquals(listOf(true, true, false), listOf(yellow, underline, SelectionActionConfig("note", "Nota")).map(EditMenu::hasIcon))
        // The icon replaces the placeholder; a ring marks it checked, not a tick.
        assertEquals("\uFFFC", EditMenu.titleText(yellow.copy(checked = true)))
        assertEquals("\uFFFC", EditMenu.titleText(underline))
        assertEquals("✓ Línea", EditMenu.titleText(SelectionActionConfig("line", "Línea", checked = true)))
        assertEquals("Nota", EditMenu.titleText(SelectionActionConfig("note", "Nota")))
    }
}
