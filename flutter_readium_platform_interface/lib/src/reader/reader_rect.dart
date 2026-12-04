import 'dart:ui' show Rect;

/// Reads a rectangle the native side sends as `{x, y, width, height}`, in logical points of the
/// reader view. `null` if it sent none.
Rect? readerRectFromJson(final Object? json) {
  if (json is! Map<String, dynamic>) return null;
  return Rect.fromLTWH(
    (json['x'] as num?)?.toDouble() ?? 0.0,
    (json['y'] as num?)?.toDouble() ?? 0.0,
    (json['width'] as num?)?.toDouble() ?? 0.0,
    (json['height'] as num?)?.toDouble() ?? 0.0,
  );
}

/// The opposite of [readerRectFromJson].
Map<String, double> readerRectToJson(final Rect rect) => {
  'x': rect.left,
  'y': rect.top,
  'width': rect.width,
  'height': rect.height,
};
