import 'dart:typed_data';

/// The page the reader shows, captured by [ReadiumReaderWidgetInterface.snapshot].
class ReaderSnapshot {
  const ReaderSnapshot({
    required this.width,
    required this.height,
    required this.rowBytes,
    required this.pixels,
    this.bgra = false,
  });

  /// Size in physical pixels.
  final int width;
  final int height;

  /// Bytes from the start of a row to the start of the next: `width * 4` or more.
  final int rowBytes;

  /// `height` rows top to bottom, four premultiplied 8-bit channels per pixel, RGBA or, with
  /// [bgra], BGRA: the native side sends the image's own bytes when they already are one of the
  /// two, so they are not copied once more.
  final Uint8List pixels;
  final bool bgra;
}
