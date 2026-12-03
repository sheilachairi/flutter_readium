import 'dart:io';

/// The Readium toolkits this fork was measured with. Mundibook's patches depend on how they behave,
/// and a new version changes that without any error, so the tests that pin them read them here.
String? swiftToolkitVersion() => RegExp(
  r'swift-toolkit\.git", \.upToNextMinor\(from: "([0-9.]+)"\)',
).firstMatch(File('ios/flutter_readium/Package.swift').readAsStringSync())?.group(1);

String? kotlinToolkitVersion() => RegExp(
  r"ext\.readium_version = '([0-9.]+)'",
).firstMatch(File('android/build.gradle').readAsStringSync())?.group(1);
