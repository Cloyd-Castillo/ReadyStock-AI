import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// D16: plain HTTP to the LAN family server is allowed for the demo, through
// the network security config only, and the typhoon feed stays HTTPS-only.
void main() {
  const res = 'android/app/src/main';

  test('the manifest uses the demo network security config', () {
    final manifest = File('$res/AndroidManifest.xml').readAsStringSync();
    expect(
      manifest,
      contains('android:networkSecurityConfig="@xml/network_security_config"'),
    );
    // Only one place decides about cleartext.
    expect(manifest, isNot(contains('usesCleartextTraffic')));
  });

  test('cleartext is allowed for the LAN, never for GDACS', () {
    final config = File('$res/res/xml/network_security_config.xml')
        .readAsStringSync();
    expect(config, contains('DEMO ONLY'));
    expect(config, contains('<base-config cleartextTrafficPermitted="true">'));
    expect(
      RegExp(
        r'<domain-config cleartextTrafficPermitted="false">\s*'
        r'<domain includeSubdomains="true">gdacs\.org</domain>',
      ).hasMatch(config),
      isTrue,
    );
  });
}
