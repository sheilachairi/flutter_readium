import 'package:flutter_test/flutter_test.dart';

import 'toolkit_versions.dart';

/// Mundibook ADR 0179. A reading position goes back to the page's first words because both toolkits
/// go to a locator by its text quote (`readium.scrollToLocator`, `TextQuoteAnchor`) and land on the
/// page where the quote starts (`scrollToRect` snaps `rect.left`). If a new version stops doing either,
/// another device opens a page off again **without any error**. So a new version fails here: measure it
/// as Mundibook's CLAUDE.md says (open a position saved on a phone on a tablet, and the other way
/// round, with another font size: the first words saved are on the page it opens), then move these.
void main() {
  test('the toolkits are still the versions the text anchor was measured with', () {
    expect(swiftToolkitVersion(), '3.11.1');
    expect(kotlinToolkitVersion(), '3.4.0');
  });
}
