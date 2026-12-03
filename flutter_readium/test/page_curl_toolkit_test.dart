import 'package:flutter_test/flutter_test.dart';

import 'toolkit_versions.dart';

/// Mundibook ADR 0171. The page curl holds the drag on iOS with a pan that swift-toolkit's
/// `UIScrollView` pans wait for (`DragHold`). If swift-toolkit stops paginating with scroll views,
/// a drag turns the page under the curl again **without any error**. So a new version fails here:
/// measure it as Mundibook's CLAUDE.md says (with "Rizo" on in the bench, a half drag cannot turn
/// the page underneath, and a tap in the middle still moves the bars), then move this number.
void main() {
  test('swift-toolkit is still the version the page curl was measured with', () {
    expect(swiftToolkitVersion(), '3.11.1');
  });
}
