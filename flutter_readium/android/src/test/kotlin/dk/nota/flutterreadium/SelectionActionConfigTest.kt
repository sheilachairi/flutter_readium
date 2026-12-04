package dk.nota.flutterreadium

import org.junit.Assert.assertEquals
import org.junit.Test

/** Mundibook ADR 0183: what Dart's `SelectionAction.toJson` sends, as the channel delivers it. */
internal class SelectionActionConfigTest {
    @Test
    fun `reads the submenu, the colour, the symbol and the mark`() {
        val actions =
            SelectionActionConfig.fromList(
                listOf(
                    mapOf(
                        "id" to "underline",
                        "title" to "Subrayar",
                        "children" to
                            listOf(
                                // Above Int.MAX_VALUE the codec sends a Long.
                                mapOf("id" to "yellow", "title" to "Amarillo", "color" to 0xFFF5C84CL, "checked" to true),
                                mapOf("id" to "line", "title" to "Línea", "symbol" to "underline"),
                                // A symbol from a newer Dart: the entry stays, with its title.
                                mapOf("id" to "strike", "title" to "Tachar", "symbol" to "strikethrough"),
                            ),
                    ),
                ),
            )

        assertEquals(
            listOf(
                SelectionActionConfig(
                    id = "underline",
                    title = "Subrayar",
                    children =
                        listOf(
                            SelectionActionConfig("yellow", "Amarillo", color = 0xFFF5C84C.toInt(), checked = true),
                            SelectionActionConfig("line", "Línea", symbol = SelectionSymbol.UNDERLINE),
                            SelectionActionConfig("strike", "Tachar"),
                        ),
                ),
            ),
            actions,
        )
    }

    @Test
    fun `an entry without an id or a title is skipped, and nothing is an empty menu`() {
        val actions =
            SelectionActionConfig.fromList(
                listOf(mapOf("title" to "Sin id"), mapOf("id" to "sin-titulo"), "no es un mapa", mapOf("id" to "note", "title" to "Nota")),
            )

        assertEquals(listOf(SelectionActionConfig("note", "Nota")), actions)
        assertEquals(emptyList<SelectionActionConfig>(), SelectionActionConfig.fromList(null))
    }
}
