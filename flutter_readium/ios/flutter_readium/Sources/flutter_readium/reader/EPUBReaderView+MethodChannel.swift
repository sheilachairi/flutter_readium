import ReadiumNavigator
import ReadiumShared
import Flutter

/// The Flutter method-channel dispatch table, registered as the channel's call
/// handler in `init`. Each case delegates to the relevant `EPUBReaderView+*` extension.
extension EPUBReaderView {

  func onMethodCall(call: FlutterMethodCall, result: @escaping FlutterResult) {
    Log.reader.debug("onMethodCall: \(call.method)")
    switch call.method {
    case "go":
      let args = call.arguments as? [Any?]
      guard let locatorStr = args?[0] as? String,
            let locator = try? Locator(legacyJSONString: locatorStr, warnings: readiumBugLogger) else {
        Log.reader.warn("go: failed to parse locator argument; ignoring navigation request")
        result(false)
        break
      }
      let animated = args?[1] as? Bool ?? false

      Task.detached(priority: .high) {
        let success = await self.goToLocator(locator, animated: animated)
        await MainActor.run() {
          result(success)
        }
      }
      break
    case "goBackward":
      let animated = call.arguments as? Bool ?? false
      let navOptions = NavigatorGoOptions(animated: animated)
      let readiumViewController = self.readiumViewController
      let scrollMode = self.readiumViewController.presentation.scroll

      if !animated && !scrollMode {
        // Mundibook ADR 0171: the page curl's turn, which captures the page it turns to as soon as
        // this returns. All of it on the main thread at once: each hop to it queues behind Flutter,
        // which runs there, and behind the frame it presents.
        Task { @MainActor in
          self.beginUserNavigation()
          let success = await self.turnWithoutAnimation { await readiumViewController.goBackward(options: navOptions) }
          self.finishUserNavigation(moved: success)
          result(success)
        }
        break
      }

      Task.detached(priority: .high) {
        await MainActor.run { self.beginUserNavigation() }
        let layoutMode = await self.readiumViewController.publication.metadata.layout ?? Layout.reflowable
        let success: Bool
        if (layoutMode == .reflowable && scrollMode == true) {
          success = await self.goBackwardInScrollMode(options: navOptions)
        } else {
          success = await readiumViewController.goBackward(options: navOptions)
        }
        await MainActor.run() {
          self.finishUserNavigation(moved: success)
          result(success)
        }
      }
      break
    case "goForward":
      let animated = call.arguments as? Bool ?? false
      let navOptions = NavigatorGoOptions(animated: animated)
      let readiumViewController = self.readiumViewController
      let scrollMode = self.readiumViewController.presentation.scroll

      if !animated && !scrollMode {
        // Mundibook ADR 0171: the page curl's turn, which captures the page it turns to as soon as
        // this returns. All of it on the main thread at once: each hop to it queues behind Flutter,
        // which runs there, and behind the frame it presents.
        Task { @MainActor in
          self.beginUserNavigation()
          let success = await self.turnWithoutAnimation { await readiumViewController.goForward(options: navOptions) }
          self.finishUserNavigation(moved: success)
          result(success)
        }
        break
      }

      Task.detached(priority: .high) {
        await MainActor.run { self.beginUserNavigation() }
        let layoutMode = await self.readiumViewController.publication.metadata.layout ?? Layout.reflowable
        let success: Bool
        if (layoutMode == .reflowable && scrollMode == true) {
          success = await self.goForwardInScrollMode(options: navOptions)
        } else {
          success = await readiumViewController.goForward(options: navOptions)
        }
        await MainActor.run() {
          self.finishUserNavigation(moved: success)
          result(success)
        }
      }
      break
    case "notifyUserNavigation":
      // The user swiped or edge-tapped the reader (detected by the Flutter
      // Listener above the platform view). Enter narration manual mode if
      // narration is currently driving the reader; otherwise a no-op.
      Task { @MainActor in
        enterManualModeIfNarrationPlaying()
        result(nil)
      }
      break
    case "snapshot":
      // Mundibook: the page curl (ADR 0171).
      Task { @MainActor in
        result(await snapshotVisiblePage())
      }
      break
    case "setDragTurnsPages":
      let enabled = call.arguments as? Bool ?? true
      Task { @MainActor in
        setDragTurnsPages(enabled)
        result(nil)
      }
      break
    case "setPreferences":
      let args = call.arguments as! [String: Any]
      Log.reader.debug("onMethodCall[setPreferences] args = \(args)")
      let oldDisableSync = self.preferences?.disableSync
      let preferences = FlutterEPUBPreferences.init(fromMap: args)
      setUserPreferences(preferences: preferences)
      self.preferences = preferences
      // Flip the runtime sync flag only on an actual `disableSync` transition.
      // `disableSynchronization` is serialized on every preferences push (non-null on
      // the Dart side), so reacting unconditionally would clobber a manual-mode override
      // set via setNarrationSyncEnabled whenever any unrelated preference (font, theme, …)
      // changes mid-playback.
      if let disableSync = preferences.disableSync, disableSync != oldDisableSync {
        setNarrationSyncEnabled(!disableSync)
      }
      result(nil)
      break
    case "applyDecorations":
      let args = call.arguments as! [Any?]
      let identifier = args[0] as! String
      let decorationsStr = args[1] as! [String]

      guard let decorations = try? decorationsStr.map({ try Decoration(fromJson: $0) }) else {
        return result(FlutterError.init(
          code: "JSON mapping error",
          message: "Could not map decorations from JSON: \(decorationsStr)",
          details: nil))
      }

      applyDecorations(decorations, forGroup: identifier)
      result(nil)
      break
    case "configureSelectionActions":
      let args = call.arguments as! [[String: Any]]
      let actions = args.compactMap { dict -> (id: String, title: String)? in
        guard let id = dict["id"] as? String, let title = dict["title"] as? String else { return nil }
        return (id: id, title: title)
      }
      containerView.configureActions(actions)
      result(nil)
      break
    case "dispose":
      Log.reader.info("Disposing readiumViewController")
      readiumViewController.view.removeFromSuperview()
      readiumViewController.delegate = nil
      FlutterReadiumPlugin.instance?.clearCurrentReaderView(ifIs: self)
      emitReaderStatusChanged(status: ReadiumReaderStatusClosed)
      result(nil)
      break
    default:
      Log.reader.warn("Unhandled call: \(call.method)")
      result(FlutterMethodNotImplemented)
      break
    }
  }
}
