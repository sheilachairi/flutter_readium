import UIKit
import XCTest
@testable import flutter_readium

/// Mundibook, ADR 0183: what Dart sends for the edit menu, read on the native side.
final class EditMenuEntryTests: XCTestCase {

  func testAnEntryKeepsItsChildrenColourSymbolAndCheck() throws {
    let entry = try XCTUnwrap(EditMenuEntry.parse([[
      "id": "highlight", "title": "Highlight",
      "children": [
        ["id": "green", "title": "Green", "color": NSNumber(value: 0x8000FF00), "checked": true],
        ["id": "line", "title": "Line", "symbol": "underline"],
      ],
    ]]).first)

    XCTAssertEqual(entry.children.map(\.id), ["green", "line"])
    let green = entry.children[0]
    XCTAssertTrue(green.checked)
    var red: CGFloat = 0, g: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
    green.color?.getRed(&red, green: &g, blue: &blue, alpha: &alpha)
    XCTAssertEqual([red, g, blue], [0, 1, 0])
    XCTAssertEqual(alpha, 128.0 / 255, accuracy: 0.001)
    XCTAssertEqual(entry.children[1].symbol, .underline)
  }

  /// An opaque colour is above Int32.max, so it arrives as a 64-bit number: its bits must survive.
  func testAnOpaqueColourKeepsItsAlpha() throws {
    let entry = try XCTUnwrap(
      EditMenuEntry.parse([["id": "pink", "title": "Pink", "color": NSNumber(value: Int64(0xFFFF0080))]]).first
    )

    var alpha: CGFloat = 0
    entry.color?.getRed(nil, green: nil, blue: nil, alpha: &alpha)
    XCTAssertEqual(alpha, 1)
  }

  func testAnUnknownSymbolLeavesTheEntryWithItsTitleAndAnEntryWithoutIdIsDropped() {
    let entries = EditMenuEntry.parse([
      ["id": "strike", "title": "Strike", "symbol": "strikethrough"],
      ["title": "No id"],
    ])

    XCTAssertEqual(entries.map(\.id), ["strike"])
    XCTAssertNil(entries[0].symbol)
  }

  func testFlatteningGivesEachSubmenuWayToItsChildren() {
    let entries = EditMenuEntry.parse([
      ["id": "highlight", "title": "Highlight", "children": [
        ["id": "green", "title": "Green"],
        ["id": "more", "title": "More", "children": [["id": "line", "title": "Line"]]],
      ]],
      ["id": "note", "title": "Note"],
    ])

    XCTAssertEqual(EditMenuEntry.flattened(entries).map(\.id), ["green", "line", "note"])
  }

  /// The bar shows a title and not an image: an icon goes alone, a checked title carries its tick, and the
  /// name is always what VoiceOver says.
  @available(iOS 16.0, *)
  func testTheBarShowsAnIconAloneAndTicksACheckedTitle() throws {
    let entries = EditMenuEntry.parse([
      ["id": "green", "title": "Green", "color": NSNumber(value: Int64(0xFF00FF00))],
      ["id": "bold", "title": "Bold", "checked": true],
    ])
    var opened: [String] = []
    var selected: [String] = []

    let elements = EditMenuEntry.elements(entries, onOpen: { opened.append($0.id) }, onSelect: { selected.append($0) })
    let actions = try XCTUnwrap(elements as? [UIAction])

    XCTAssertEqual(actions.map(\.title), ["", "\u{2713} Bold"])
    XCTAssertNotNil(actions[0].image)
    XCTAssertEqual(actions.map(\.accessibilityLabel), ["Green", "Bold"])
    XCTAssertEqual(actions[1].state, .on)
  }
}
