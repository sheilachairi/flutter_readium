package dk.nota.flutterreadium

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorFilter
import android.graphics.Paint
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.Drawable
import android.os.Build
import android.text.SpannableString
import android.text.Spanned
import android.text.style.DynamicDrawableSpan
import android.text.style.ImageSpan
import android.view.Menu
import kotlin.math.roundToInt

/**
 * Mundibook, ADR 0183: the entries an `ActionMode` shows, one level at a time.
 *
 * The floating toolbar has no submenus and no row of colours. Tapping an entry with children swaps the level
 * and the mode is invalidated, so the same toolbar shows them without closing or losing the selection.
 */
internal class EditMenu(
    private val root: () -> List<SelectionActionConfig>,
) {
    sealed interface Tap {
        data class Chosen(
            val id: String,
        ) : Tap

        /** The entry opened its children: invalidate the mode to show them. */
        data object Opened : Tap

        data object Ignored : Tap
    }

    private var level: List<SelectionActionConfig>? = null

    /** What the menu shows now. */
    val entries: List<SelectionActionConfig>
        get() = level ?: root()

    /** Back to the first level, when a new menu opens. */
    fun reset() {
        level = null
    }

    fun tap(itemId: Int): Tap {
        val entry = entries.getOrNull(itemId - ITEM_ID_OFFSET) ?: return Tap.Ignored
        if (entry.children.isEmpty()) return Tap.Chosen(entry.id)
        level = entry.children
        return Tap.Opened
    }

    /** Replaces what [menu] shows with [entries]. [context] gives the density and the colour of the text. */
    fun populate(
        menu: Menu,
        context: Context,
    ) {
        menu.clear()
        val ink = inkColor(context)
        val density = context.resources.displayMetrics.density
        entries.forEachIndexed { index, entry ->
            val item = menu.add(Menu.NONE, ITEM_ID_OFFSET + index, index, title(entry, ink, density))
            // The icon has no text: the name is what a screen reader says, ticked when checked, as the title is.
            if (hasIcon(entry) && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                item.contentDescription = if (entry.checked) "$CHECK ${entry.title}" else entry.title
            }
        }
    }

    companion object {
        /** Menu item ids start here, clear of the system's. */
        const val ITEM_ID_OFFSET = 100

        /** A colour or a symbol is drawn as an icon, in place of the title. */
        fun hasIcon(entry: SelectionActionConfig): Boolean = entry.color != null || entry.symbol != null

        /**
         * The text of an entry: the placeholder its icon replaces, if it has one; otherwise the title, ticked when
         * checked. A checked icon carries a ring instead.
         */
        fun titleText(entry: SelectionActionConfig): String =
            when {
                hasIcon(entry) -> ICON_PLACEHOLDER
                entry.checked -> "$CHECK ${entry.title}"
                else -> entry.title
            }

        private fun title(
            entry: SelectionActionConfig,
            ink: Int,
            density: Float,
        ): CharSequence {
            val text = titleText(entry)
            if (!hasIcon(entry)) return text
            val icon = MenuIcon(entry.color, entry.symbol, entry.checked, ink, density)
            // The toolbar draws its titles and nothing else: the icon goes in the text, as an image.
            val align =
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    DynamicDrawableSpan.ALIGN_CENTER
                } else {
                    DynamicDrawableSpan.ALIGN_BASELINE
                }
            return SpannableString(text).apply {
                setSpan(ImageSpan(icon, align), 0, length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            }
        }

        /** The colour of the toolbar's text, from the theme it takes: the ring and the symbol are drawn in it. */
        private fun inkColor(context: Context): Int {
            val attributes = context.obtainStyledAttributes(intArrayOf(android.R.attr.textColorPrimary))
            return try {
                attributes.getColor(0, Color.BLACK)
            } finally {
                attributes.recycle()
            }
        }

        private const val ICON_PLACEHOLDER = "\uFFFC"
        private const val CHECK = "\u2713" // ✓
    }
}

/**
 * Mundibook, ADR 0183: the icon of an entry, the size iOS draws it: a filled circle in its [color], or its
 * [symbol] in [ink], and a ring in [ink] when [checked], as Apple Books marks the chosen one.
 */
internal class MenuIcon(
    private val color: Int?,
    private val symbol: SelectionSymbol?,
    private val checked: Boolean,
    private val ink: Int,
    private val density: Float,
) : Drawable() {
    private val side = (SIDE_DP * density).roundToInt()
    private val ring = RING_DP * density
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)

    init {
        setBounds(0, 0, side, side)
    }

    override fun getIntrinsicWidth(): Int = side

    override fun getIntrinsicHeight(): Int = side

    override fun draw(canvas: Canvas) {
        val cx = bounds.exactCenterX()
        val cy = bounds.exactCenterY()
        val radius = bounds.width() / 2f
        if (color != null) {
            paint.style = Paint.Style.FILL
            paint.color = color
            canvas.drawCircle(cx, cy, radius - 2 * ring, paint)
        }
        if (symbol == SelectionSymbol.UNDERLINE) drawUnderline(canvas, cx, cy)
        if (checked) {
            paint.style = Paint.Style.STROKE
            paint.strokeWidth = ring
            paint.color = ink
            canvas.drawCircle(cx, cy, radius - ring / 2, paint)
        }
    }

    /** A bold U with its line below, the pair centred. */
    private fun drawUnderline(
        canvas: Canvas,
        cx: Float,
        cy: Float,
    ) {
        paint.style = Paint.Style.FILL
        paint.color = ink
        paint.typeface = Typeface.DEFAULT_BOLD
        paint.textSize = SYMBOL_DP * density
        paint.textAlign = Paint.Align.CENTER
        val capHeight = paint.textSize * CAP_HEIGHT
        val gap = LINE_GAP_DP * density
        val thickness = LINE_DP * density
        val baseline = cy + (capHeight - gap - thickness) / 2
        canvas.drawText(UNDERLINED_LETTER, cx, baseline, paint)
        val half = paint.measureText(UNDERLINED_LETTER) / 2
        canvas.drawRect(cx - half, baseline + gap, cx + half, baseline + gap + thickness, paint)
    }

    override fun setAlpha(alpha: Int) = Unit

    override fun setColorFilter(colorFilter: ColorFilter?) = Unit

    // Deprecated, but abstract: Drawable still asks for it.
    @Suppress("OVERRIDE_DEPRECATION")
    override fun getOpacity(): Int = PixelFormat.TRANSLUCENT

    private companion object {
        /** The canvas iOS gives a swatch, 26 pt; the circle leaves two rings of room. */
        const val SIDE_DP = 26f
        const val RING_DP = 2f
        const val SYMBOL_DP = 15f
        const val LINE_GAP_DP = 2f
        const val LINE_DP = 1.5f

        /** The height of a capital, as a share of the text size, in the system font. */
        const val CAP_HEIGHT = 0.7f
        const val UNDERLINED_LETTER = "U"
    }
}
