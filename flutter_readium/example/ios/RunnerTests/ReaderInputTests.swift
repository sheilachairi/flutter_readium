import Flutter
import XCTest
import UIKit
import WebKit
@_spi(ExperimentalTargetElement) @testable import ReadiumNavigator
import ReadiumShared
@testable import flutter_readium

@MainActor
final class ReaderInputTests: XCTestCase {
  private static var nextViewIdentifier: Int64 = 281

  // Mundibook ADR 0171. The hold makes every scroll view wait for it, leaves taps alone, and cancels
  // the web view's touches when it recognises, as the scroll it replaces does. Without the cancel the
  // page never got a `pointercancel`, Readium's tap observers kept waiting for that finger's
  // `pointerup`, and from the first page curl on no tap reached the navigator.
  func testTheDragHoldStopsScrollingButNotTapsAndCancelsTheWebViewTouches() {
    let root = UIView()
    let scroll = UIScrollView()
    root.addSubview(scroll)
    let tap = UITapGestureRecognizer()
    scroll.addGestureRecognizer(tap)

    let hold = DragHold(on: root)

    // Any drag, whatever its direction: checking it made a real finger's trembling start fail, and the
    // scroll then turned the page under the curl.
    XCTAssertNil(hold.pan.delegate?.gestureRecognizerShouldBegin?(hold.pan))
    XCTAssertTrue(hold.gestureRecognizer(hold.pan, shouldBeRequiredToFailBy: scroll.panGestureRecognizer))
    XCTAssertFalse(hold.gestureRecognizer(hold.pan, shouldBeRequiredToFailBy: tap))
    XCTAssertTrue(hold.gestureRecognizer(hold.pan, shouldRecognizeSimultaneouslyWith: tap))
    XCTAssertTrue(hold.pan.cancelsTouchesInView)

    hold.detach()
    XCTAssertNil(hold.pan.view)
  }

  // Mundibook ADR 0171. A turn without animation into another resource waits for the page change
  // that reports it, and only for one to another resource: the change of an earlier turn inside the
  // same resource can still be on its way, and the curl would capture a page not yet in place.
  func testATurnIntoAnotherResourceLandsOnlyOnAChangeToAnotherResource() async {
    let landing = TurnLanding(from: "chapter1.xhtml")
    let started = Date()
    let waiting = Task { await landing.wait(seconds: 10) }
    await Task.yield()

    XCTAssertFalse(landing.land(on: "chapter1.xhtml"))
    XCTAssertTrue(landing.land(on: "chapter2.xhtml"))
    await waiting.value

    XCTAssertLessThan(Date().timeIntervalSince(started), 1)
  }

  func testATurnThatLandedBeforeItWaitsDoesNotWait() async {
    let landing = TurnLanding(from: "chapter1.xhtml")
    XCTAssertTrue(landing.land(on: "chapter2.xhtml"))

    let started = Date()
    await landing.wait(seconds: 10)
    XCTAssertLessThan(Date().timeIntervalSince(started), 1)
  }

  // Without a page change, the curl stops waiting as Flutter did: it does not freeze.
  func testATurnThatNeverLandsStopsWaiting() async {
    let landing = TurnLanding(from: "chapter1.xhtml")
    let started = Date()
    await landing.wait(seconds: 0.05)
    XCTAssertLessThan(Date().timeIntervalSince(started), 1)
  }

  // Inside a resource the page is in place as soon as the turn returns; waiting for the page change,
  // some 300 ms later, leaves the sheet still after a quick curl.
  func testATurnInsideTheSameWebViewDoesNotWaitForThePageChange() async {
    let (window, root, _, _) = twoWebViews()
    let turns = PageCurlTurns(landingTimeout: 10)
    let started = Date()

    let moved = await turns.turn(in: root, from: "chapter1.xhtml") { true }

    XCTAssertTrue(moved)
    XCTAssertLessThan(Date().timeIntervalSince(started), 1)
    withExtendedLifetime(window) {}
  }

  // Into another resource the new web view may still be placing itself: the curl would capture it
  // half done.
  func testATurnIntoAnotherWebViewWaitsForTheChangeToTheResourceItTurnedTo() async {
    let (window, root, first, second) = twoWebViews()
    let turns = PageCurlTurns(landingTimeout: 10)
    var landedWhileWaiting = false

    let moved = await turns.turn(in: root, from: "chapter1.xhtml") {
      first.isHidden = true
      second.isHidden = false
      Task { @MainActor in
        turns.pageChangeSent(to: "chapter2.xhtml")
        landedWhileWaiting = true
      }
      return true
    }

    XCTAssertTrue(moved)
    XCTAssertTrue(landedWhileWaiting)
    withExtendedLifetime(window) {}
  }

  func testTheVisibleWebViewIsTheOneUnderTheMiddleAndNotHidden() {
    let (window, root, first, second) = twoWebViews()
    XCTAssertIdentical(PageCurlTurns.visibleWebView(in: root), first)

    first.isHidden = true
    second.isHidden = false
    XCTAssertIdentical(PageCurlTurns.visibleWebView(in: root), second)

    second.frame.origin.x = root.bounds.width
    XCTAssertNil(PageCurlTurns.visibleWebView(in: root))
    withExtendedLifetime(window) {}
  }

  // WebKit's bytes go as they are when Flutter can read them: redrawing them cost a copy of the whole
  // page and a colour conversion on every turn.
  func testASnapshotInBGRASendsItsOwnBytesWithTheirRowLength() throws {
    let image = try XCTUnwrap(
      image(bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGImageByteOrderInfo.order32Little.rawValue))

    let message = PageCurlPixels.message(for: image)

    XCTAssertEqual(message["format"] as? String, "bgra")
    XCTAssertEqual(message["rowBytes"] as? Int, image.bytesPerRow)
    XCTAssertEqual((message["pixels"] as? FlutterStandardTypedData)?.data.count, image.bytesPerRow * image.height)
  }

  // Without the alpha byte, Flutter would read the skipped one as the alpha: the page could come out
  // transparent.
  func testASnapshotWithoutAlphaIsDrawnIntoRGBA() throws {
    let image = try XCTUnwrap(
      image(bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGImageByteOrderInfo.order32Little.rawValue))

    let message = PageCurlPixels.message(for: image)

    XCTAssertEqual(message["format"] as? String, "rgba")
    XCTAssertEqual(message["rowBytes"] as? Int, image.width * 4)
    XCTAssertEqual((message["pixels"] as? FlutterStandardTypedData)?.data.count, image.width * 4 * image.height)
  }

  private func twoWebViews() -> (UIWindow, UIView, WKWebView, WKWebView) {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
    let root = UIView(frame: window.bounds)
    window.addSubview(root)
    let first = WKWebView(frame: root.bounds)
    let second = WKWebView(frame: root.bounds)
    second.isHidden = true
    root.addSubview(first)
    root.addSubview(second)
    return (window, root, first, second)
  }

  private func image(bitmapInfo: UInt32) -> CGImage? {
    let context = CGContext(
      data: nil, width: 3, height: 2, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: bitmapInfo)
    context?.setFillColor(UIColor.red.cgColor)
    context?.fill(CGRect(x: 0, y: 0, width: 3, height: 2))
    return context?.makeImage()
  }

  func testImageTapsTakePriorityOverPageTurnsAndControls() async {
    for x in [50.0, 200.0, 350.0] {
      let navigator = InputTestNavigator()
      var images = 0
      var toggles = 0
      let adapter = bindEPUBInput(to: navigator, onImage: { _, _ in images += 1; return true }, onCenterTap: { toggles += 1 })
      let image = ImageContentElement(
        locator: Locator(href: URL(string: "chapter.xhtml")!, mediaType: .xhtml),
        embeddedLink: Link(href: "image.png", mediaType: .png))

      await navigator.tap(x: x, image: image)

      XCTAssertEqual(images, 1)
      XCTAssertEqual(navigator.turns, 0)
      XCTAssertEqual(toggles, 0)
      withExtendedLifetime(adapter) {}
    }
  }

  func testOrdinaryTapsStillNavigateOrToggleControls() async {
    let navigator = InputTestNavigator()
    var toggles = 0
    let adapter = bindEPUBInput(to: navigator, onImage: { _, _ in XCTFail("Unexpected image action"); return false }, onCenterTap: { toggles += 1 })

    await navigator.tap(x: 350)
    XCTAssertEqual(navigator.turns, 1)
    XCTAssertEqual(toggles, 0)
    await navigator.tap(x: 200)
    XCTAssertEqual(navigator.turns, 1)
    XCTAssertEqual(toggles, 1)
    withExtendedLifetime(adapter) {}
  }

  func testIgnoredPageImagesStillAllowNavigationAndControls() async {
    let navigator = InputTestNavigator()
    var toggles = 0
    let adapter = bindEPUBInput(to: navigator, onImage: { _, _ in false }, onCenterTap: { toggles += 1 })
    let image = ImageContentElement(
      locator: Locator(href: URL(string: "chapter.xhtml")!, mediaType: .xhtml),
      embeddedLink: Link(href: "page.png", mediaType: .png))

    await navigator.tap(x: 350, image: image)
    XCTAssertEqual(navigator.turns, 1)
    XCTAssertEqual(toggles, 0)
    await navigator.tap(x: 200, image: image)
    XCTAssertEqual(navigator.turns, 1)
    XCTAssertEqual(toggles, 1)
    withExtendedLifetime(adapter) {}
  }

  func testStopClearsCueHeldDuringFailedNavigation() async throws {
    try await withReader { reader in
      reader.beginUserNavigation()
      _ = await reader.syncToLocator(self.cue, animated: false)
      XCTAssertNotNil(reader.suppressedSyncCue)

      reader.resetForNarrationStop()
      reader.finishUserNavigation(moved: false)

      XCTAssertNil(reader.suppressedSyncCue)
      XCTAssertNil(reader.pendingSyncReplay)
      XCTAssertNil(reader.lastSyncLocator)
      XCTAssertEqual(reader.userNavigationsInFlight, 0)
    }
  }

  func testStopCancelsReplayAlreadyQueuedByFailedNavigation() async throws {
    try await withReader { reader in
      reader.beginUserNavigation()
      _ = await reader.syncToLocator(self.cue, animated: false)
      reader.finishUserNavigation(moved: false)
      let replay = try XCTUnwrap(reader.pendingSyncReplay)

      reader.resetForNarrationStop()
      await replay.value

      XCTAssertTrue(replay.isCancelled)
      XCTAssertNil(reader.lastSyncLocator)
      XCTAssertNil(reader.suppressedSyncCue)
    }
  }

  private var cue: Locator {
    Locator(href: URL(string: "chapter.xhtml")!, mediaType: .xhtml, locations: .init(fragments: ["cue"]))
  }

  private func withReader(_ body: (EPUBReaderView) async throws -> Void) async throws {
    let registrar = try XCTUnwrap(FlutterReadiumPlugin.registrar)
    let previous = FlutterReadiumPlugin.instance
    let plugin = FlutterReadiumPlugin()
    let publication = inputTestPublication()
    plugin.currentPublication = publication
    FlutterReadiumPlugin.instance = plugin
    defer { FlutterReadiumPlugin.instance = previous }
    let viewIdentifier = Self.nextViewIdentifier
    Self.nextViewIdentifier += 1
    let reader = EPUBReaderView(
      frame: CGRect(x: 0, y: 0, width: 400, height: 800), viewIdentifier: viewIdentifier,
      arguments: ["pubIdentifier": "input-test"], registrar: registrar, publication: publication)
    defer {
      reader.channel.setMethodCallHandler(nil)
      reader.readiumViewController.delegate = nil
      plugin.clearCurrentReaderView(ifIs: reader)
    }
    try await body(reader)
  }
}

private func inputTestPublication() -> Publication {
  Publication(manifest: Manifest(metadata: Metadata(title: "Synthetic input test"), readingOrder: [Link(href: "chapter.xhtml", mediaType: .xhtml)]))
}

@MainActor
private final class InputTestNavigator: @preconcurrency VisualNavigator {
  let publication = inputTestPublication()
  let currentLocation: Locator? = nil
  let view: UIView! = UIView(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
  let presentation = VisualNavigatorPresentation(readingProgression: .ltr, scroll: false, axis: .horizontal)
  var turns = 0
  private var observers: [(InputObservableToken, InputObserving)] = []

  func go(to locator: Locator, options: NavigatorGoOptions) async -> Bool { false }
  func go(to link: Link, options: NavigatorGoOptions) async -> Bool { false }
  func goForward(options: NavigatorGoOptions) async -> Bool { turns += 1; return true }
  func goBackward(options: NavigatorGoOptions) async -> Bool { turns += 1; return true }

  func addObserver(_ observer: InputObserving) -> InputObservableToken {
    let token = InputObservableToken()
    observers.append((token, observer))
    return token
  }

  func removeObserver(_ token: InputObservableToken) {
    observers.removeAll { $0.0 == token }
  }

  func tap(x: Double, image: ImageContentElement? = nil) async {
    let target = image.map { PointerEvent.TargetElement(frame: .zero, content: $0) }
    for phase in [PointerEvent.Phase.down, .up] {
      var event = PointerEvent(pointer: .touch(TouchPointer(id: 1)), phase: phase, location: CGPoint(x: x, y: 300), modifiers: [], targetElement: target)
      for (_, observer) in observers {
        if await observer.didReceive(event) { event.phase = .cancel }
      }
    }
  }
}
