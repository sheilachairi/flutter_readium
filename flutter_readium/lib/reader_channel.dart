import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'flutter_readium.dart';

enum _ReaderChannelMethodInvoke {
  applyDecorations,
  configureSelectionActions,
  go,
  goBackward,
  goForward,
  notifyUserNavigation,
  setDragTurnsPages,
  showMenu,
  snapshot,
  dispose,
  setPreferences,
}

/// Internal use only.
/// Used by ReadiumReaderWidget to talk to the native widget.
class ReadiumReaderChannel extends MethodChannel {
  /// Creates a channel bound to [name]. [onReaderReady] is called when the
  /// native navigator first reports content on screen. [onPageChanged] is
  /// called when the native navigator reports a page change.
  /// [onExternalLinkActivated] is called when an external (non-publication)
  /// link is tapped.
  ReadiumReaderChannel(
    super.name, {
    required this.onReaderReady,
    required this.onPageChanged,
    this.onNativeTap,
    this.onInputTurn,
    this.onExternalLinkActivated,
    this.onTextSelected,
    this.onSelectionAction,
    this.onDecorationInteraction,
    this.onImageTapped,
    this.onInternalLinkActivated,
  }) {
    setMethodCallHandler(onMethodCall);
  }

  static final _log = ReadiumLog.tag('ReaderChannel');

  /// Called once when the native reader first reports content on screen.
  ///
  /// This is a best-effort, per-platform signal, not a paint callback. Android
  /// fires it from the navigator's resource-loaded callback; iOS fires it from
  /// the first navigator location change. If the native navigator never
  /// reports either, this is never called.
  ///
  /// The argument tells whether this native reader reports taps through [onNativeTap]. Readers
  /// that do not (PDF, comics) leave tap classification to the Flutter pointer observer.
  final void Function(bool nativeTapFeedback) onReaderReady;

  /// Called for a native tap that content did not consume. `true` is a center tap that toggles
  /// the controls; `false` is an edge tap, which only hides them.
  final void Function(bool toggleControls)? onNativeTap;

  /// Called after each page turn asked for by input on the reader (an edge tap or an arrow key), with whether it
  /// moved. Mundibook, ADR 0184.
  final void Function(InputTurnEvent)? onInputTurn;

  /// Called by the native side whenever the visible page changes.
  final void Function(Locator) onPageChanged;

  /// Called when the reader activates a link that points outside the publication.
  void Function(String)? onExternalLinkActivated;

  /// Called when the user selects text in the reader.
  void Function(TextSelectionEvent)? onTextSelected;

  /// Called when the user taps a configured editing action on selected text.
  void Function(SelectionActionEvent)? onSelectionAction;

  /// Called when the user interacts with an existing decoration.
  void Function(DecorationInteractionEvent)? onDecorationInteraction;

  /// Called when the user taps an image in the EPUB.
  void Function(ImageTapEvent)? onImageTapped;

  /// Called when the reader follows an internal (in-publication) link. Notify-only.
  void Function(InternalLinkEvent)? onInternalLinkActivated;

  /// Go e.g. navigate to a specific locator in the publication.
  Future<void> go(
    final Locator locator, {
    required final bool isAudioBookWithText,
    final bool animated = false,
  }) {
    _log.d('$name: $locator, $animated');

    return _invokeMethod(_ReaderChannelMethodInvoke.go, [
      json.encode(locator.toTextLocator()),
      animated,
      isAudioBookWithText,
    ]);
  }

  /// Go to the previous page. Whether it moved: not before the first page.
  Future<bool> goBackward({final bool animated = true}) async {
    _log.d('$name: $animated');
    return await _invokeMethod<bool>(_ReaderChannelMethodInvoke.goBackward, animated) ?? false;
  }

  /// Go to the next page. Whether it moved: not past the last page.
  Future<bool> goForward({final bool animated = true}) async {
    _log.d('$name: $animated');
    return await _invokeMethod<bool>(_ReaderChannelMethodInvoke.goForward, animated) ?? false;
  }

  /// Captures the page on screen. `null` where the native side does not capture (Android).
  Future<ReaderSnapshot?> snapshot() async {
    final result = await _invokeMethod<Map<Object?, Object?>>(_ReaderChannelMethodInvoke.snapshot);
    if (result == null) return null;
    final width = result['width']! as int;
    return ReaderSnapshot(
      width: width,
      height: result['height']! as int,
      rowBytes: result['rowBytes'] as int? ?? width * 4,
      pixels: result['pixels']! as Uint8List,
      bgra: result['format'] == 'bgra',
    );
  }

  /// Shows the native edit menu anchored to [rect]; the id chosen, or `null`. An [UnsupportedError]
  /// where the native side has no such menu.
  Future<String?> showMenu(Rect rect, List<SelectionAction> actions) async {
    try {
      return await _invokeMethod<String>(_ReaderChannelMethodInvoke.showMenu, {
        'rect': readerRectToJson(rect),
        'actions': actions.map((a) => a.toJson()).toList(),
      });
    } on PlatformException catch (e) {
      if (e.code == 'UNSUPPORTED') throw UnsupportedError(e.message ?? 'showMenu');
      rethrow;
    }
  }

  /// Whether a horizontal drag turns the page natively.
  Future<void> setDragTurnsPages(bool enabled) {
    _log.d('$name: $enabled');
    return _invokeMethod(_ReaderChannelMethodInvoke.setDragTurnsPages, enabled);
  }

  /// Signals that the user manually interacted with the reader (a swipe, or an edge-tap on
  /// readers without native tap feedback). The native side enters narration "manual mode"
  /// if narration is currently driving the reader; otherwise it is a no-op.
  Future<void> notifyUserNavigation() {
    _log.d(name);
    return _invokeMethod(_ReaderChannelMethodInvoke.notifyUserNavigation);
  }

  /// Set EPUB preferences.
  Future<void> setEPUBPreferences(EPUBPreferences preferences) async {
    await _invokeMethod(
      _ReaderChannelMethodInvoke.setPreferences,
      preferences.toJson(),
    );
  }

  /// Set PDF preferences.
  Future<void> setPDFPreferences(PDFPreferences preferences) async {
    await _invokeMethod(
      _ReaderChannelMethodInvoke.setPreferences,
      preferences.toJson(),
    );
  }

  /// Apply decorations to the reader.
  Future<void> applyDecorations(
    String id,
    List<ReaderDecoration> decorations,
  ) async => await _invokeMethod(_ReaderChannelMethodInvoke.applyDecorations, [
    id,
    decorations.map((d) => json.encode(d.toJson())).toList(),
  ]);

  /// Configure the native selection context menu actions.
  Future<void> configureSelectionActions(List<SelectionAction> actions) async => await _invokeMethod(
    _ReaderChannelMethodInvoke.configureSelectionActions,
    actions.map((a) => a.toJson()).toList(),
  );

  /// Tears down the method channel handler and signals the native side to clean up.
  Future<void> dispose() async {
    try {
      await _invokeMethod(_ReaderChannelMethodInvoke.dispose);
    } on Object catch (_) {
      // ignore
    }

    setMethodCallHandler(null);
  }

  /// Handles method calls from the native platform.
  Future<dynamic> onMethodCall(final MethodCall call) async {
    try {
      switch (call.method) {
        case 'onReaderReady':
          _log.d('onReaderReady');
          onReaderReady(call.arguments == true);

          return null;
        case 'onNativeTap':
          onNativeTap?.call(call.arguments == true);

          return null;
        case 'onInputTurn':
          final args = Map<String, dynamic>.from(call.arguments as Map);
          onInputTurn?.call(InputTurnEvent.fromJson(args));

          return null;
        case 'onPageChanged':
          final args = call.arguments as String;
          final locatorJson = json.decode(args) as Map<String, dynamic>;
          final locator = Locator.fromJson(locatorJson);
          _log.d('onPageChanged $locator');

          if (locator == null) {
            _log.w('onPageChanged received empty locator');
            return null;
          }

          onPageChanged(locator);

          return null;
        case 'onExternalLinkActivated':
          final link = call.arguments as String;
          _log.d('onExternalLinkActivated $link');
          onExternalLinkActivated?.call(link);

          return null;
        case 'onTextSelected':
          final args = call.arguments as String;
          final eventJson = json.decode(args) as Map<String, dynamic>;
          final event = TextSelectionEvent.fromJson(eventJson);
          _log.d('onTextSelected ${event.selectedText}');
          onTextSelected?.call(event);

          return null;
        case 'onSelectionAction':
          final args = call.arguments as String;
          final eventJson = json.decode(args) as Map<String, dynamic>;
          final event = SelectionActionEvent.fromJson(eventJson);
          _log.d('onSelectionAction ${event.actionId}');
          onSelectionAction?.call(event);

          return null;
        case 'onDecorationInteraction':
          final args = call.arguments as String;
          final eventJson = json.decode(args) as Map<String, dynamic>;
          final event = DecorationInteractionEvent.fromJson(eventJson);
          _log.d('onDecorationInteraction ${event.decorationId}');
          onDecorationInteraction?.call(event);

          return null;
        case 'onImageTapped':
          final args = call.arguments as String;
          final eventJson = json.decode(args) as Map<String, dynamic>;
          final event = ImageTapEvent.fromJson(eventJson);
          _log.d('onImageTapped ${event.href}');
          onImageTapped?.call(event);

          return null;
        case 'onInternalLinkActivated':
          final args = Map<String, dynamic>.from(call.arguments as Map);
          final event = InternalLinkEvent.fromJson(args);
          _log.d('onInternalLinkActivated ${event.target.href}');
          onInternalLinkActivated?.call(event);

          return null;
        default:
          throw UnimplementedError('Unhandled call ${call.method}');
      }
    } on Object catch (e, st) {
      _log.e(e, data: call.method, stackTrace: st);
    }
  }

  /// Invokes a method on the native platform with optional arguments.
  Future<T?> _invokeMethod<T>(
    final _ReaderChannelMethodInvoke method, [
    final dynamic arguments,
  ]) {
    _log.d(() => arguments == null ? '$method' : '$method: $arguments');

    return invokeMethod<T>(method.name, arguments);
  }
}
