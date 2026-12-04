package dk.nota.flutterreadium

/**
 * Represents a configured selection action from Dart.
 * These map to custom context menu items shown when text is selected.
 *
 * Mundibook, ADR 0183: an action may open [children] in the same menu, show a [color] swatch (a 32-bit
 * ARGB value) or a [symbol], and be [checked], as Dart's `SelectionAction`.
 */
data class SelectionActionConfig(
    val id: String,
    val title: String,
    val children: List<SelectionActionConfig> = emptyList(),
    val color: Int? = null,
    val symbol: SelectionSymbol? = null,
    val checked: Boolean = false,
) {
    companion object {
        /** Reads the list Dart sends, as `SelectionAction.toJson`. Entries without an id or a title are skipped. */
        fun fromList(value: Any?): List<SelectionActionConfig> =
            (value as? List<*>).orEmpty().mapNotNull { entry ->
                val map = entry as? Map<*, *> ?: return@mapNotNull null
                val id = map["id"] as? String ?: return@mapNotNull null
                val title = map["title"] as? String ?: return@mapNotNull null
                SelectionActionConfig(
                    id = id,
                    title = title,
                    children = fromList(map["children"]),
                    // An ARGB value above Int.MAX_VALUE arrives as a Long; `toInt` keeps its bits.
                    color = (map["color"] as? Number)?.toInt(),
                    symbol = SelectionSymbol.fromJson(map["symbol"]),
                    checked = map["checked"] as? Boolean ?: false,
                )
            }
    }
}

/** Mundibook, ADR 0183: a symbol drawn in place of the title, as Dart's `SelectionSymbol`. */
enum class SelectionSymbol(
    val json: String,
) {
    /** An underlined U: underline instead of fill. */
    UNDERLINE("underline"),
    ;

    companion object {
        /** `null` for a symbol this version does not know: the entry shows its title. */
        fun fromJson(value: Any?): SelectionSymbol? = entries.firstOrNull { it.json == value }
    }
}
