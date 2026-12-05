import 'package:flutter_readium/flutter_readium.dart';
import 'package:flutter_readium/reader_widget.dart' show selectionActionsChanged;
import 'package:flutter_test/flutter_test.dart';

/// Mundibook, ADR 0184: the selection menu changes while the book is open, and the native reader only hears about
/// it when something it shows changed.
void main() {
  const yellow = SelectionAction(id: 'highlight', title: 'Highlight', color: 0xFFFFD54F);

  test('the same actions, built again, are not a change', () {
    expect(
      selectionActionsChanged(
        const [yellow],
        const [SelectionAction(id: 'highlight', title: 'Highlight', color: 0xFFFFD54F)],
      ),
      isFalse,
    );
  });

  test('another colour, a child or a mark is a change', () {
    expect(
      selectionActionsChanged(
        const [yellow],
        const [
          SelectionAction(id: 'highlight', title: 'Highlight', color: 0xFF81D4FA),
        ],
      ),
      isTrue,
    );
    expect(
      selectionActionsChanged(
        const [yellow],
        const [
          SelectionAction(id: 'highlight', title: 'Highlight', color: 0xFFFFD54F, checked: true),
        ],
      ),
      isTrue,
    );
    expect(
      selectionActionsChanged(
        const [yellow],
        const [
          SelectionAction(
            id: 'highlight',
            title: 'Highlight',
            color: 0xFFFFD54F,
            children: [SelectionAction(id: 'blue', title: 'Blue')],
          ),
        ],
      ),
      isTrue,
    );
  });

  test('the order is a change: it is the order of the menu', () {
    const note = SelectionAction(id: 'note', title: 'Note');
    expect(selectionActionsChanged(const [yellow, note], const [note, yellow]), isTrue);
  });
}
