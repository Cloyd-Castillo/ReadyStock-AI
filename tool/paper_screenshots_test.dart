// D6: screenshots of the app with the demo data, for the paper.
//
// Not part of the normal test run (it lives in tool/). Run with:
//   flutter test --update-goldens tool/paper_screenshots_test.dart
// The PNG files are written to tool/screenshots/.
//
// Real fonts are loaded from the Flutter SDK so the text is readable (tests
// otherwise draw every letter as a box).

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_stock/api/api_service.dart';
import 'package:ready_stock/main.dart';
import 'package:ready_stock/screens/account_screen.dart';
import 'package:ready_stock/screens/tutorial/tutorial_controller.dart';

final _today = DateTime(2027, 1, 15, 9, 30);

Future<void> _loadFonts() async {
  // flutter_tester runs from <flutter>/bin/cache/artifacts/engine/<platform>/.
  final cache = File(Platform.resolvedExecutable).parent.parent.parent.parent;
  final fonts = '${cache.path}/artifacts/material_fonts';
  Future<ByteData> read(String name) async =>
      ByteData.sublistView(await File('$fonts/$name').readAsBytes());
  final roboto = FontLoader('Roboto')
    ..addFont(read('roboto-regular.ttf'))
    ..addFont(read('roboto-medium.ttf'))
    ..addFont(read('roboto-bold.ttf'));
  final icons = FontLoader('MaterialIcons')
    ..addFont(read('materialicons-regular.otf'));
  await Future.wait([roboto.load(), icons.load()]);
}

Future<void> _shot(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  await expectLater(
    find.byType(ReadyStockApp),
    matchesGoldenFile('screenshots/$name.png'),
  );
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('paper screenshots', (tester) async {
    await tester.runAsync(_loadFonts);
    tester.view.physicalSize = const Size(780, 1690);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    final store = LocalStore(
      MemoryStorage()
        ..value =
            '{"settings": {"tutorial_version_done": '
            '${currentTutorialVersion()}}}',
      now: () => _today,
    );
    ApiService.instance = store;
    final demo = await tester.runAsync(
      () => File(demoDataAsset).readAsString(),
    );
    await store.loadDemoData(jsonDecode(demo!) as Map<String, dynamic>);

    await tester.pumpWidget(const ReadyStockApp());
    await _shot(tester, '01_dashboard');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -500));
    await _shot(tester, '01b_dashboard_readiness');

    // Item details: forecast for Rice.
    await _tap(tester, find.byKey(const ValueKey('nav-1')));
    await _shot(tester, '02_inventory');
    await tester.enterText(find.byType(TextField), 'Rice');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Rice').last);
    await _shot(tester, '03_item_rice');

    // Deduct 6 Rice: the unusual-amount check (F5).
    await _tap(tester, find.text('Deduct Stock'));
    await tester.enterText(find.byType(TextField), '6');
    await _tap(tester, find.text('OK'));
    await _shot(tester, '04_unusual_amount');
    await _tap(tester, find.text('Continue'));
    await _shot(tester, '05_item_rice_after');
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Readiness Assistant after the deduction (F2, F4, shopping list).
    await _tap(tester, find.byKey(const ValueKey('nav-0')));
    await _tap(tester, find.byKey(const ValueKey('readiness-card')));
    await _shot(tester, '06_readiness');

    // Disaster mode and the relief plan for 5 days (F6, F11).
    await _tap(tester, find.byType(Switch).first);
    for (var i = 0; i < 2; i++) {
      await _tap(tester, find.byKey(const ValueKey('relief-days-plus')));
    }
    await tester.ensureVisible(find.byKey(const ValueKey('relief-days')));
    await _shot(tester, '07_relief_plan');
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Notifications (forecast, low, expiry, waste).
    await _tap(tester, find.byKey(const ValueKey('nav-3')));
    await _shot(tester, '08_notifications');

    // Family Sync sign-in (F8, F9).
    await _tap(tester, find.byKey(const ValueKey('nav-4')));
    await _shot(tester, '09_settings');
    await _tap(tester, find.byKey(const ValueKey('setting-family')));
    expect(find.byType(AccountScreen), findsOneWidget);
    await _shot(tester, '10_family_sync');
  });
}
