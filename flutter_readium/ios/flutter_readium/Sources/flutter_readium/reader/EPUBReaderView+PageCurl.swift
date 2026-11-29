import Flutter
import ObjectiveC
import ReadiumNavigator
import ReadiumShared
import UIKit
import WebKit

/// Mundibook: what a page curl drawn in Flutter needs from iOS, where Flutter can neither read the
/// native view's pixels nor take a drag from it without breaking later taps (see Mundibook ADR 0171).
extension EPUBReaderView {

  /// Captures the visible page, for `PageCurlPixels.message(for:)`.
  @MainActor
  func snapshotVisiblePage() async -> [String: Any]? {
    guard let webView = PageCurlTurns.visibleWebView(in: readiumViewController.view) else { return nil }
    // At 2x at most: three times the pixels on a 3x screen cost time on every turn, and while the
    // sheet moves 2x is as sharp.
    let configuration = WKSnapshotConfiguration()
    let scale = webView.window?.screen.scale ?? 2
    configuration.snapshotWidth = NSNumber(value: Double(webView.bounds.width * min(scale, 2) / scale))
    guard let image = try? await webView.takeSnapshot(configuration: configuration),
      let cgImage = image.cgImage
    else { return nil }
    // Off the main thread, which Flutter and WebKit share and which presents every frame.
    return await Task.detached(priority: .userInitiated) { PageCurlPixels.message(for: cgImage) }.value
  }

  /// Puts or removes the pan that holds Readium's scroll views still. Taps keep reaching them.
  @MainActor
  func setDragTurnsPages(_ enabled: Bool) {
    if enabled {
      dragHold?.detach()
      dragHold = nil
    } else if dragHold == nil {
      dragHold = DragHold(on: readiumViewController.view)
    }
  }

  /// Turns without animation and returns once the page it turned to can be captured. See
  /// `PageCurlTurns`.
  @MainActor
  func turnWithoutAnimation(_ turn: @MainActor () async -> Bool) async -> Bool {
    await curlTurns.turn(
      in: readiumViewController.view, from: readiumViewController.currentLocation?.href.string, turn)
  }

  /// Called as each page change is sent to Flutter.
  @MainActor
  func pageChangeSent(_ locator: Locator) {
    curlTurns.pageChangeSent(to: locator.href.string)
  }

  private static var dragHoldKey: UInt8 = 0

  private var dragHold: DragHold? {
    get { objc_getAssociatedObject(self, &Self.dragHoldKey) as? DragHold }
    set { objc_setAssociatedObject(self, &Self.dragHoldKey, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
  }

  private static var curlTurnsKey: UInt8 = 0

  @MainActor
  private var curlTurns: PageCurlTurns {
    if let turns = objc_getAssociatedObject(self, &Self.curlTurnsKey) as? PageCurlTurns { return turns }
    let turns = PageCurlTurns()
    objc_setAssociatedObject(self, &Self.curlTurnsKey, turns, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    return turns
  }
}

/// The turns without animation of a page curl, and when the page they turn to can be captured.
///
/// Inside a resource that is at once: the turn scrolls the same web view, and the snapshot waits
/// for the screen to update. Into another resource it is not: the new web view may still be
/// placing itself, and it is in place when the page change that reports it is sent to Flutter, which
/// comes some 300 ms after the page is shown (Readium polls the location every 100 ms, and the
/// change is then enriched with JavaScript): waiting for it on every turn leaves the sheet still
/// after a quick curl.
///
/// It depends on Readium giving each resource its own web view, and on `emitOnPageChanged` sending
/// a change for each resource it lands on. If a rebase changes either, a curl into the next chapter
/// shows a page not yet in place, or waits its whole timeout.
@MainActor
final class PageCurlTurns {
  private let landingTimeout: Double
  private var landings: [TurnLanding] = []

  /// As long as Flutter waited for the page change.
  init(landingTimeout: Double = 4) {
    self.landingTimeout = landingTimeout
  }

  func turn(in root: UIView, from href: String?, _ turn: @MainActor () async -> Bool) async -> Bool {
    let before = Self.visibleWebView(in: root)
    // Waiting from before the turn, because the change can be sent before the turn returns.
    let landing = TurnLanding(from: href)
    landings.append(landing)
    defer { landings.removeAll { $0 === landing } }

    let moved = await turn()
    if moved, Self.visibleWebView(in: root) !== before {
      await landing.wait(seconds: landingTimeout)
    }
    return moved
  }

  func pageChangeSent(to href: String) {
    landings.removeAll { $0.land(on: href) }
  }

  /// Readium keeps the neighbouring resources loaded beside the visible one: the visible web view
  /// is the one under the middle of the navigator. Nothing of the navigator lives inside a web view.
  static func visibleWebView(in root: UIView) -> WKWebView? {
    let middle = CGPoint(x: root.bounds.midX, y: root.bounds.midY)
    var pending: [UIView] = [root]
    while let view = pending.popLast() {
      if let webView = view as? WKWebView {
        if !webView.isHidden, webView.window != nil, webView.convert(webView.bounds, to: root).contains(middle) {
          return webView
        }
        continue
      }
      pending.append(contentsOf: view.subviews)
    }
    return nil
  }
}

/// What Flutter needs to make the image of a snapshot.
enum PageCurlPixels {
  /// The image's own bytes when they already are 8-bit premultiplied sRGB, BGRA or RGBA, with
  /// their row length: redrawing them cost a copy of the whole page and a colour conversion on every
  /// turn. Anything else is drawn into RGBA.
  static func message(for image: CGImage) -> [String: Any] {
    let width = image.width
    let height = image.height
    if let format = ownFormat(of: image), let data = image.dataProvider?.data as Data?,
      data.count >= image.bytesPerRow * height
    {
      return [
        "width": width, "height": height, "rowBytes": image.bytesPerRow, "format": format,
        "pixels": FlutterStandardTypedData(bytes: data),
      ]
    }

    var pixels = Data(count: width * height * 4)
    pixels.withUnsafeMutableBytes { buffer in
      guard
        let context = CGContext(
          data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
          bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
      else { return }
      context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    }
    return [
      "width": width, "height": height, "rowBytes": width * 4, "format": "rgba",
      "pixels": FlutterStandardTypedData(bytes: pixels),
    ]
  }

  /// Without the alpha byte (`noneSkipFirst`) the bytes cannot go as they are: Flutter would read
  /// the skipped byte as the alpha.
  static func ownFormat(of image: CGImage) -> String? {
    guard image.bitsPerComponent == 8, image.bitsPerPixel == 32,
      (image.colorSpace?.name as String?) == (CGColorSpace.sRGB as String)
    else { return nil }
    switch (image.alphaInfo, image.byteOrderInfo) {
    case (.premultipliedFirst, .order32Little): return "bgra"
    case (.premultipliedLast, .order32Big), (.premultipliedLast, .orderDefault): return "rgba"
    default: return nil
    }
  }
}

/// A turn into another resource, waiting for the page change that reports it.
///
/// Only a change to another resource than the one the turn started from counts: the change of an
/// earlier turn inside that resource can still be on its way, and it says nothing of this one.
@MainActor
final class TurnLanding {
  private let fromHref: String?
  private var landed = false
  private var continuation: CheckedContinuation<Void, Never>?

  init(from href: String?) {
    fromHref = href
  }

  /// Whether this change is the one it waits for.
  func land(on href: String) -> Bool {
    guard href != fromHref else { return false }
    finish()
    return true
  }

  /// Returns once it has landed, or after `seconds` without landing.
  func wait(seconds: Double) async {
    guard !landed else { return }
    let timeout = Task { @MainActor [weak self] in
      try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
      guard !Task.isCancelled else { return }
      self?.finish()
    }
    await withCheckedContinuation { continuation = $0 }
    timeout.cancel()
  }

  private func finish() {
    landed = true
    continuation?.resume()
    continuation = nil
  }
}

/// A pan on the navigator's root view that every scroll-view pan below it has to wait for. While it
/// is attached, any drag recognises it and nothing scrolls, so no page turns;
/// it asks at gesture time, so it also holds the web views Readium creates later.
///
/// **Any drag, whatever its direction.** A real finger trembles as it starts, and a check of its
/// direction fails now and then on an iPhone: the scroll then turns the page under the curl at the
/// same time, and the page's touches are never cancelled. Paginated EPUB has no vertical scroll to
/// lose, and taps and long presses do not drag.
///
/// It cancels the web view's touches when it recognises, as the scroll view it replaces does: the
/// page then gets a `pointercancel`, and Readium's tap observers go back to idle. Without it they
/// wait for that finger's `pointerup`, which is lost when it lands on a link or a decoration or the
/// page changed under it, and from then on no tap reaches the navigator.
///
/// It depends on Readium paginating with `UIScrollView` pans (its `PaginationView` and each
/// spread's web view). If a rebase changes that, a drag turns the page under the curl again,
/// without any error.
final class DragHold: NSObject, UIGestureRecognizerDelegate {
  let pan = UIPanGestureRecognizer()

  init(on view: UIView) {
    super.init()
    pan.cancelsTouchesInView = true
    pan.delaysTouchesBegan = false
    pan.delaysTouchesEnded = false
    pan.delegate = self
    view.addGestureRecognizer(pan)
  }

  func detach() {
    pan.view?.removeGestureRecognizer(pan)
  }

  func gestureRecognizer(
    _ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer
  ) -> Bool {
    other is UIPanGestureRecognizer && other.view is UIScrollView
  }

  /// Everything but the scroll pans it holds, text selection included, keeps working alongside it.
  func gestureRecognizer(
    _ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
  ) -> Bool {
    !(other is UIPanGestureRecognizer && other.view is UIScrollView)
  }
}
