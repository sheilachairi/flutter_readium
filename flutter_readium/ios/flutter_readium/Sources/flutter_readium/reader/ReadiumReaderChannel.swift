import Flutter
import ReadiumShared

class ReadiumReaderChannel: FlutterMethodChannel {
  // Compiles fine without this init, but then mysteriously crashes later with EXC_BAD_ACCESS when calling any member function later.
  init(name: String, binaryMessenger messenger: FlutterBinaryMessenger) {
    super.init(
      name: name, binaryMessenger: messenger, codec: FlutterStandardMethodCodec.sharedInstance(),
      taskQueue: nil)
  }

  /// `nativeTapFeedback` tells Dart that this reader reports taps via `onNativeTap`.
  func onReaderReady(nativeTapFeedback: Bool = false) {
    invokeMethod("onReaderReady", arguments: nativeTapFeedback)
  }

  /// A tap that content did not consume: `toggleControls` for a center tap, otherwise an edge tap.
  func onNativeTap(toggleControls: Bool) {
    invokeMethod("onNativeTap", arguments: toggleControls)
  }

  /// A page turn asked for by input on the reader, with whether it moved (Mundibook, ADR 0184).
  func onInputTurn(forward: Bool, moved: Bool) {
    invokeMethod("onInputTurn", arguments: ["forward": forward, "moved": moved])
  }

  func onPageChanged(locator: Locator) {
    invokeMethod("onPageChanged", arguments: try? locator.jsonString())
  }

  func onExternalLinkActivated(url: URL) {
    invokeMethod("onExternalLinkActivated", arguments: url.absoluteString as String?)
  }

  func onInternalLinkActivated(from: Locator?, link: Link) {
    guard let target = try? link.jsonString() else {
      Log.reader.warn("::onInternalLinkActivated. Failed to serialise link: \(link.href)")
      return
    }
    let fromJson: Any = (try? from?.jsonString()) ?? NSNull()
    invokeMethod("onInternalLinkActivated", arguments: ["from": fromJson, "target": target])
  }

  func onTextSelected(locator: Locator, selectedText: String?) {
    var json: [String: Any] = [:]
    if let locatorString = try? locator.jsonString(),
       let locatorData = locatorString.data(using: .utf8),
       let locatorJson = try? JSONSerialization.jsonObject(with: locatorData) {
      json["locator"] = locatorJson
    }
    if let selectedText = selectedText {
      json["selectedText"] = selectedText
    }
    if let data = try? JSONSerialization.data(withJSONObject: json),
       let jsonString = String(data: data, encoding: .utf8) {
      invokeMethod("onTextSelected", arguments: jsonString)
    }
  }

  func onSelectionAction(actionId: String, locator: Locator, selectedText: String?) {
    var json: [String: Any] = ["actionId": actionId]
    if let locatorString = try? locator.jsonString(),
       let locatorData = locatorString.data(using: .utf8),
       let locatorJson = try? JSONSerialization.jsonObject(with: locatorData) {
      json["locator"] = locatorJson
    }
    if let selectedText = selectedText {
      json["selectedText"] = selectedText
    }
    if let data = try? JSONSerialization.data(withJSONObject: json),
       let jsonString = String(data: data, encoding: .utf8) {
      invokeMethod("onSelectionAction", arguments: jsonString)
    }
  }

  func onImageTapped(href: String, alt: String?, frame: CGRect?) {
    var json: [String: Any] = ["href": href]
    if let alt = alt, !alt.isEmpty {
      json["alt"] = alt
    }
    if let frame = frame {
      json["rect"] = Self.rectJson(frame)
    }
    if let data = try? JSONSerialization.data(withJSONObject: json),
       let jsonString = String(data: data, encoding: .utf8) {
      invokeMethod("onImageTapped", arguments: jsonString)
    } else {
      Log.reader.warn("::onImageTapped. Failed to serialise JSON for href: \(href)")
    }
  }

  /// A rectangle as `readerRectFromJson` reads it on the Dart side.
  static func rectJson(_ rect: CGRect) -> [String: CGFloat] {
    ["x": rect.origin.x, "y": rect.origin.y, "width": rect.size.width, "height": rect.size.height]
  }

  /// The opposite of [rectJson], for a rectangle Dart sends back.
  static func rect(fromJson value: Any?) -> CGRect? {
    guard let json = value as? [String: Any] else { return nil }
    func number(_ key: String) -> CGFloat { CGFloat((json[key] as? NSNumber)?.doubleValue ?? 0) }
    return CGRect(x: number("x"), y: number("y"), width: number("width"), height: number("height"))
  }

  // Mundibook, ADR 0183: `rect` says where the decoration is, so its menu can be anchored to it.
  func onDecorationInteraction(decorationId: String, group: String, type: String, locator: Locator?, rect: CGRect?) {
    var json: [String: Any] = [
      "decorationId": decorationId,
      "group": group,
      "type": type,
    ]
    if let rect = rect {
      json["rect"] = Self.rectJson(rect)
    }
    if let locator = locator,
       let locatorString = try? locator.jsonString(),
       let locatorData = locatorString.data(using: .utf8),
       let locatorJson = try? JSONSerialization.jsonObject(with: locatorData) {
      json["locator"] = locatorJson
    }
    if let data = try? JSONSerialization.data(withJSONObject: json),
       let jsonString = String(data: data, encoding: .utf8) {
      invokeMethod("onDecorationInteraction", arguments: jsonString)
    }
  }
}
