import Flutter
import ObjectiveC
import ReadiumNavigator
import ReadiumShared
import UIKit

// Mundibook, ADR 0183: the selection menu with submenus, colours and a marked entry, and the same menu
// anchored to a tapped decoration. swift-toolkit only takes a title per action.

/// One entry of the edit menu, as Dart's `SelectionAction` sends it.
struct EditMenuEntry {
  let id: String
  let title: String
  let children: [EditMenuEntry]
  let color: UIColor?
  let symbol: Symbol?
  let checked: Bool

  /// Dart's `SelectionSymbol`, by its name. One this version does not know leaves the entry with its title.
  enum Symbol: String {
    case underline

    var systemName: String {
      switch self {
      case .underline: "underline"
      }
    }
  }

  init?(json: [String: Any]) {
    guard let id = json["id"] as? String, let title = json["title"] as? String else { return nil }
    self.id = id
    self.title = title
    children = EditMenuEntry.parse(json["children"])
    // A 32-bit ARGB value. Above Int32.max it arrives as a 64-bit number; `uint32Value` keeps its bits.
    color = (json["color"] as? NSNumber).map { EditMenuEntry.color(argb: $0.uint32Value) }
    symbol = (json["symbol"] as? String).flatMap(Symbol.init(rawValue:))
    checked = json["checked"] as? Bool ?? false
  }

  static func parse(_ value: Any?) -> [EditMenuEntry] {
    (value as? [[String: Any]] ?? []).compactMap(EditMenuEntry.init(json:))
  }

  /// iOS 15 has no submenus: each one gives way to its children.
  static func flattened(_ entries: [EditMenuEntry]) -> [EditMenuEntry] {
    entries.flatMap { $0.children.isEmpty ? [$0] : flattened($0.children) }
  }

  private static func color(argb: UInt32) -> UIColor {
    UIColor(
      red: CGFloat((argb >> 16) & 0xFF) / 255,
      green: CGFloat((argb >> 8) & 0xFF) / 255,
      blue: CGFloat(argb & 0xFF) / 255,
      alpha: CGFloat((argb >> 24) & 0xFF) / 255
    )
  }

  /// The elements of one level of the menu, for its horizontal bar.
  ///
  /// The bar shows the title of an action and ignores its image, so a colour or a symbol is its image alone,
  /// with its title for VoiceOver. An entry with children does not open a `UIMenu`: that one carries its
  /// title as a header over the children. It calls `onOpen`, which shows them as a level of their own.
  @available(iOS 16.0, *)
  static func elements(
    _ entries: [EditMenuEntry],
    onOpen: @escaping (EditMenuEntry) -> Void,
    onSelect: @escaping (String) -> Void
  ) -> [UIMenuElement] {
    entries.map { entry in
      let image = entry.icon
      // The bar does not show `.on`: a checked icon has its ring, and a checked title its tick, as on Android.
      let title = image != nil ? "" : entry.checked ? "\u{2713} \(entry.title)" : entry.title
      let action = UIAction(
        title: title,
        image: image,
        state: entry.checked ? .on : .off
      ) { _ in
        if entry.children.isEmpty { onSelect(entry.id) } else { onOpen(entry) }
      }
      action.accessibilityLabel = entry.title
      return action
    }
  }

  /// A filled circle in its colour, or its symbol, and the chosen one inside a ring, as Apple Books marks it:
  /// the bar does not show `.on`. `alwaysOriginal`: a menu tints template images with its own colour.
  private var icon: UIImage? {
    guard color != nil || symbol != nil else { return nil }
    let side: CGFloat = 26
    let ring: CGFloat = 2
    let bounds = CGRect(x: 0, y: 0, width: side, height: side)
    let glyph = symbol.flatMap {
      UIImage(systemName: $0.systemName, withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold))?
        .withTintColor(.label, renderingMode: .alwaysOriginal)
    }
    return UIGraphicsImageRenderer(size: bounds.size).image { _ in
      if let color {
        color.setFill()
        UIBezierPath(ovalIn: bounds.insetBy(dx: 2 * ring, dy: 2 * ring)).fill()
      }
      if let glyph {
        glyph.draw(at: CGPoint(x: (side - glyph.size.width) / 2, y: (side - glyph.size.height) / 2))
      }
      guard checked else { return }
      UIColor.label.setStroke()
      let outline = UIBezierPath(ovalIn: bounds.insetBy(dx: ring / 2, dy: ring / 2))
      outline.lineWidth = ring
      outline.stroke()
    }.withRenderingMode(.alwaysOriginal)
  }
}

/// Puts our entries into the selection menu.
///
/// swift-toolkit 3.11.1 builds that menu in `WebView.buildMenu(with:)`, a `WKWebView` subclass, and does not
/// call `super` (swift-toolkit #509): nothing further up the responder chain sees the menu. So its
/// implementation is wrapped: the original first, then ours. The class name and the override are what this
/// depends on; `text_selection_menu_toolkit_test.dart` fails when the swift-toolkit version changes.
@available(iOS 16.0, *)
enum EditMenuHook {
  static let webViewClassName = "ReadiumNavigator.WebView"

  /// Wraps the method once per process. `false` if swift-toolkit no longer has it where expected: our entries
  /// then go to swift-toolkit as on iOS 15, flattened and by title (`toolkitSelectionActions`).
  static let installed: Bool = {
    let selector = #selector(UIResponder.buildMenu(with:))
    guard let webViewClass = NSClassFromString(webViewClassName),
          let method = class_getInstanceMethod(webViewClass, selector) else {
      Log.reader.warn("EditMenuHook: \(webViewClassName) not found; the selection menu has titles only")
      return false
    }
    // Only its own override: wrapping an inherited one would change every responder's menu.
    if let superclass = class_getSuperclass(webViewClass),
       class_getInstanceMethod(superclass, selector) == method {
      Log.reader.warn("EditMenuHook: \(webViewClassName) no longer overrides buildMenu(with:)")
      return false
    }

    typealias BuildMenu = @convention(c) (AnyObject, Selector, AnyObject) -> Void
    let original = unsafeBitCast(method_getImplementation(method), to: BuildMenu.self)
    let wrapped: @convention(block) (AnyObject, AnyObject) -> Void = { webView, builder in
      original(webView, selector, builder)
      // UIKit builds menus on the main thread, but a C block cannot say so.
      MainActor.assumeIsolated {
        guard let view = webView as? UIView, let builder = builder as? UIMenuBuilder else { return }
        readerView(around: view)?.insertSelectionMenu(into: builder)
      }
    }
    method_setImplementation(method, imp_implementationWithBlock(wrapped))
    return true
  }()

  @MainActor
  private static func readerView(around view: UIView) -> EPUBReaderView? {
    var current: UIView? = view
    while let candidate = current {
      if let container = candidate as? EPUBContainerView { return container.readerView }
      current = candidate.superview
    }
    return nil
  }
}

/// A menu of ours, anchored to a rect of the reader: the one of a decoration, and a level of the selection menu.
/// Tapping an entry with children shows them in its place, as the next level, and the answer is still pending.
@available(iOS 16.0, *)
final class EditMenuPresenter: NSObject, UIEditMenuInteractionDelegate {
  private var interaction: UIEditMenuInteraction?
  private var entries: [EditMenuEntry] = []
  private var rect: CGRect = .zero
  private var pending: ((String?) -> Void)?
  /// The level to show once the menu on screen has gone: UIKit closes a menu when one of its actions is chosen.
  private var nextLevel: [EditMenuEntry]?
  /// Which `present` a menu belongs to, in its configuration's identifier: one still closing must not answer the
  /// next.
  private var generation = 0

  init(view: UIView) {
    super.init()
    let interaction = UIEditMenuInteraction(delegate: self)
    view.addInteraction(interaction)
    self.interaction = interaction
  }

  /// `onResult` gets the id chosen, or nil when the menu closes without one. It is called once.
  func present(_ entries: [EditMenuEntry], at rect: CGRect, onResult: @escaping (String?) -> Void) {
    // A menu still open answers nothing: only one can be on screen.
    close()
    // UIKit shows no menu without entries, and would never say it closed.
    guard !entries.isEmpty else { return onResult(nil) }
    generation += 1
    self.rect = rect
    pending = onResult
    show(entries)
  }

  /// The menu on screen, if any, answers nil and goes.
  func close() {
    nextLevel = nil
    finish(nil)
    interaction?.dismissMenu()
  }

  private func show(_ entries: [EditMenuEntry]) {
    self.entries = entries
    // Its `present` travels with the menu, so one still closing is told apart from the next.
    let configuration = UIEditMenuConfiguration(
      identifier: NSNumber(value: generation),
      sourcePoint: CGPoint(x: rect.midX, y: rect.midY)
    )
    interaction?.presentEditMenu(with: configuration)
  }

  func editMenuInteraction(
    _ interaction: UIEditMenuInteraction,
    menuFor configuration: UIEditMenuConfiguration,
    suggestedActions: [UIMenuElement]
  ) -> UIMenu? {
    UIMenu(children: EditMenuEntry.elements(
      entries,
      onOpen: { [weak self] entry in self?.nextLevel = entry.children },
      onSelect: { [weak self] id in self?.finish(id) }
    ))
  }

  func editMenuInteraction(_ interaction: UIEditMenuInteraction, targetRectFor configuration: UIEditMenuConfiguration) -> CGRect {
    rect
  }

  func editMenuInteraction(
    _ interaction: UIEditMenuInteraction,
    willDismissMenuFor configuration: UIEditMenuConfiguration,
    animator: any UIEditMenuInteractionAnimating
  ) {
    // After the animation: a chosen entry has answered by then, and an opened one has left its level.
    let closing = (configuration.identifier as? NSNumber)?.intValue
    animator.addCompletion { [weak self] in
      guard let self, closing == generation else { return }
      if let level = nextLevel {
        nextLevel = nil
        show(level)
      } else {
        finish(nil)
      }
    }
  }

  private func finish(_ id: String?) {
    guard let pending else { return }
    self.pending = nil
    pending(id)
  }
}

extension EPUBReaderView {

  /// The selection actions from Dart. `EditMenuHook` reads them each time the menu is built, so a change (the
  /// colour in use) shows the next time. Without it, swift-toolkit keeps the titles it got when the navigator
  /// was created, flattened.
  func configureSelectionMenu(_ entries: [EditMenuEntry]) {
    selectionMenu = entries
    _ = Self.toolkitSelectionActions(entries, in: containerView)
  }

  /// The editing actions swift-toolkit has to show for `entries`: none where `EditMenuHook` puts them in. Without
  /// it (iOS 15, or swift-toolkit no longer where the hook expects it), each entry with children gives way to
  /// them, by title, through `containerView`'s action slots.
  static func toolkitSelectionActions(_ entries: [EditMenuEntry], in containerView: EPUBContainerView) -> [EditingAction] {
    if #available(iOS 16.0, *), EditMenuHook.installed { return [] }
    guard !entries.isEmpty else { return [] }
    containerView.configureActions(EditMenuEntry.flattened(entries).map { (id: $0.id, title: $0.title) })
    return containerView.editingActions()
  }

  /// The first level goes into the web view's own menu. A level below is ours, over the selection, which stays.
  @available(iOS 16.0, *)
  func insertSelectionMenu(into builder: UIMenuBuilder) {
    guard !selectionMenu.isEmpty else { return }
    let children = EditMenuEntry.elements(
      selectionMenu,
      onOpen: { [weak self] entry in self?.showSelectionLevel(entry.children) },
      onSelect: { [weak self] id in self?.handleSelectionAction(actionId: id) }
    )
    builder.insertChild(UIMenu(title: "", options: .displayInline, children: children), atStartOfMenu: .standardEdit)
  }

  @available(iOS 16.0, *)
  private func showSelectionLevel(_ entries: [EditMenuEntry]) {
    guard let navigatorView = readiumViewController.view else { return }
    // swift-toolkit gives the frame in the navigator's coordinates; without one, the menu goes to the middle.
    let frame = readiumViewController.currentSelection?.frame ?? CGRect(origin: navigatorView.center, size: .zero)
    let rect = navigatorView.convert(frame, to: containerView)
    // On the next turn: the web view's menu is still closing.
    DispatchQueue.main.async { [weak self] in
      self?.editMenu.present(entries, at: rect) { id in
        if let id { self?.handleSelectionAction(actionId: id) }
      }
    }
  }

  /// `showMenu` from Dart. iOS 15 has no `UIEditMenuInteraction`: `UNSUPPORTED`, and the app shows its own.
  func showMenu(arguments: Any?, result: @escaping FlutterResult) {
    guard #available(iOS 16.0, *) else {
      result(FlutterError(code: "UNSUPPORTED", message: "No edit menu without a selection before iOS 16", details: nil))
      return
    }
    let args = arguments as? [String: Any]
    guard let rect = ReadiumReaderChannel.rect(fromJson: args?["rect"]) else {
      result(FlutterError(code: "InvalidArgument", message: "showMenu needs a rect", details: nil))
      return
    }
    editMenu.present(EditMenuEntry.parse(args?["actions"]), at: rect) { id in result(id) }
  }

  /// Answers and closes a menu of ours still open, when the reader goes.
  func closeEditMenu() {
    guard #available(iOS 16.0, *) else { return }
    (editMenuPresenter as? EditMenuPresenter)?.close()
  }

  /// The one presenter of this reader, made the first time.
  @available(iOS 16.0, *)
  private var editMenu: EditMenuPresenter {
    if let presenter = editMenuPresenter as? EditMenuPresenter { return presenter }
    let presenter = EditMenuPresenter(view: containerView)
    editMenuPresenter = presenter
    return presenter
  }
}
