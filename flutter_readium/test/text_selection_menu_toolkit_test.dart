import 'package:flutter_test/flutter_test.dart';

import 'toolkit_versions.dart';

/// Mundibook ADR 0183. On iOS the selection menu gets its submenus and colours by wrapping
/// `buildMenu(with:)` of swift-toolkit's `ReadiumNavigator.WebView`, which builds the menu there and
/// does not call `super`. If swift-toolkit renames that class or stops overriding the method, the hook
/// logs a warning and the menu falls back to our entries flattened, by title, as on iOS 15, **without any error**. So a new version fails
/// here: measure it as Mundibook's CLAUDE.md says (in the bench, select text, tap "Subrayar" and pick a
/// colour; tap a highlight and change its colour from its menu), then move this number.
///
/// On Android, kotlin-toolkit has to keep taking `selectionActionModeCallback` and `OnActivatedEvent`
/// has to keep its `rect`: both fail to compile if they go.
void main() {
  test('swift-toolkit is still the version the selection menu was measured with', () {
    expect(swiftToolkitVersion(), '3.11.1');
  });
}
