package dk.nota.flutterreadium

import android.graphics.RectF
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import org.json.JSONObject
import org.readium.r2.shared.publication.Link
import org.readium.r2.shared.publication.Locator
import org.readium.r2.shared.util.AbsoluteUrl

internal class ReadiumReaderChannel(
    messenger: BinaryMessenger,
    name: String,
) : MethodChannel(messenger, name),
    CoroutineScope by CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate) {
    fun onReaderReady(nativeTapFeedback: Boolean) = launch { invokeMethod("onReaderReady", nativeTapFeedback) }

    fun onNativeTap(toggleControls: Boolean) = launch { invokeMethod("onNativeTap", toggleControls) }

    /** Mundibook, ADR 0184. */
    fun onInputTurn(
        forward: Boolean,
        moved: Boolean,
    ) = launch { invokeMethod("onInputTurn", mapOf("forward" to forward, "moved" to moved)) }

    fun onPageChanged(locator: Locator?) =
        launch {
            invokeMethod(
                "onPageChanged",
                locator?.toJSON().toString(),
            )
        }

    fun onExternalLinkActivated(url: AbsoluteUrl) = launch { invokeMethod("onExternalLinkActivated", url.toString()) }

    fun onInternalLinkActivated(
        from: Locator?,
        link: Link,
    ) = launch {
        invokeMethod(
            "onInternalLinkActivated",
            mapOf(
                // Readium-owned objects cross the bridge as JSON strings.
                "from" to from?.toJSON()?.toString(),
                "target" to link.toJSON().toString(),
            ),
        )
    }

    fun onTextSelected(
        locator: Locator,
        selectedText: String?,
    ) = launch {
        val json =
            JSONObject().apply {
                put("locator", locator.toJSON())
                put("selectedText", selectedText ?: JSONObject.NULL)
            }
        invokeMethod("onTextSelected", json.toString())
    }

    fun onSelectionAction(
        actionId: String,
        locator: Locator,
        selectedText: String?,
    ) = launch {
        val json =
            JSONObject().apply {
                put("actionId", actionId)
                put("locator", locator.toJSON())
                put("selectedText", selectedText ?: JSONObject.NULL)
            }
        invokeMethod("onSelectionAction", json.toString())
    }

    fun onImageTapped(json: String) = launch { invokeMethod("onImageTapped", json) }

    fun onDecorationInteraction(
        decorationId: String,
        group: String,
        type: String,
        locator: Locator?,
        // Mundibook, ADR 0183: where the decoration is, in dp of the reader view, to anchor its menu.
        rectDp: RectF? = null,
    ) = launch {
        val json =
            JSONObject().apply {
                put("decorationId", decorationId)
                put("group", group)
                put("type", type)
                if (locator != null) put("locator", locator.toJSON()) else put("locator", JSONObject.NULL)
                if (rectDp != null) {
                    put(
                        "rect",
                        JSONObject().apply {
                            put("x", rectDp.left.toDouble())
                            put("y", rectDp.top.toDouble())
                            put("width", rectDp.width().toDouble())
                            put("height", rectDp.height().toDouble())
                        },
                    )
                }
            }
        invokeMethod("onDecorationInteraction", json.toString())
    }
}
