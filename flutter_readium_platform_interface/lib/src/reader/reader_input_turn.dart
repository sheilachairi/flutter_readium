import 'package:meta/meta.dart';

/// A page turn asked for by input on the reader itself (an edge tap or an arrow key), with whether it moved.
///
/// Mundibook (ADR 0184): a turn that did not move is how the app learns that the reader tried to go past the
/// last page (or before the first), which the native reader otherwise keeps to itself.
@immutable
class InputTurnEvent {
  const InputTurnEvent({required this.forward, required this.moved});

  factory InputTurnEvent.fromJson(final Map<String, dynamic> map) =>
      InputTurnEvent(forward: map['forward'] == true, moved: map['moved'] == true);

  /// `true` towards the end of the publication, whatever the reading progression.
  final bool forward;

  /// `false` when the navigator did not turn: at the edge of the publication.
  final bool moved;

  @override
  bool operator ==(final Object other) => other is InputTurnEvent && other.forward == forward && other.moved == moved;

  @override
  int get hashCode => Object.hash(forward, moved);

  @override
  String toString() => 'InputTurnEvent(forward: $forward, moved: $moved)';
}
