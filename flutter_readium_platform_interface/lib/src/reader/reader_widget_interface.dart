import '../index.dart';

abstract class ReadiumReaderWidgetInterface {
  /// Call to navigate the reader to a location.
  Future<void> go(
    final Locator locator, {
    required final bool isAudioBookWithText,
    final bool animated = false,
  });

  /// Go to previous page. Whether it moved: not before the first page.
  Future<bool> goBackward({final bool animated = true});

  /// Go to next page. Whether it moved: not past the last page.
  Future<bool> goForward({final bool animated = true});

  /// Captures the page on screen, so a page-turn animation can draw it.
  ///
  /// iOS only, where Flutter cannot read the native view's pixels. Returns `null` elsewhere: on
  /// Android, `RenderRepaintBoundary.toImage` already sees the reader.
  Future<ReaderSnapshot?> snapshot();

  /// Whether a horizontal drag turns the page natively. `true` by default.
  ///
  /// Set it to `false` while something above the reader turns pages itself from the drag, such as
  /// a page curl that reads the pointer with a `Listener`. Taps keep reaching the reader.
  ///
  /// iOS only: there, a Flutter recognizer that wins a drag over the native view stops later taps
  /// from reaching it, so the drag has to be held natively. A no-op elsewhere, where a Flutter
  /// recognizer above the reader can take the drag.
  Future<void> setDragTurnsPages(bool enabled);

  /// Set EPUB preferences
  Future<void> setEPUBPreferences(EPUBPreferences preferences);

  /// Set PDF preferences
  Future<void> setPDFPreferences(PDFPreferences preferences);

  /// Apply decorations
  Future<void> applyDecorations(String id, List<ReaderDecoration> decorations);
}
