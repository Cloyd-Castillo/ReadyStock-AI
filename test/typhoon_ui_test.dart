import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_stock/api/api_service.dart';
import 'package:ready_stock/data/typhoon.dart';
import 'package:ready_stock/main.dart';
import 'package:ready_stock/screens/notification_screen.dart';
import 'package:ready_stock/screens/readiness_screen.dart';
import 'package:ready_stock/screens/settings_screen.dart';

import 'support/storage.dart';

final _clock = DateTime(2026, 12, 5, 12);

/// A storm about 190 km from Metro Manila.
const _nearStorm = CycloneEvent(
  eventId: 7,
  gdacsName: 'ADA-26',
  alertLevel: 'Orange',
  isCurrent: true,
  lat: 16.0,
  lon: 122.0,
  affectsPhilippines: true,
);

LocalStore _store({bool online = true}) {
  final store = LocalStore(
    tutorialDoneStorage(),
    now: () => _clock,
    cyclones: () async => online
        ? const [_nearStorm]
        : throw const TyphoonUnavailable('no connection'),
  );
  ApiService.instance = store;
  return store;
}

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 4800);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Future<void> _pump(WidgetTester tester, Widget screen) async {
  _tall(tester);
  await tester.pumpWidget(MaterialApp(home: screen));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('opening the app checks for storms and says so', (tester) async {
    final store = _store();
    await store.updateSettings({'region': 'NCR'});
    _tall(tester);
    await tester.pumpWidget(const ReadyStockApp());
    await tester.pumpAndSettle();

    expect(find.text('Typhoon alert: see Notifications.'), findsOneWidget);
    final alerts = await store.listNotifications();
    expect(alerts.single.type, 'disaster_alert');
  });

  testWidgets('offline, the app opens normally with no message', (
    tester,
  ) async {
    _store(online: false);
    _tall(tester);
    await tester.pumpWidget(const ReadyStockApp());
    await tester.pumpAndSettle();

    expect(find.text('Recent Activity'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a typhoon alert can turn on disaster mode', (tester) async {
    final store = _store();
    await store.updateSettings({'region': 'NCR'});
    await store.checkTyphoons();
    await _pump(tester, const NotificationsScreen());

    expect(
      find.text('Tropical cyclone Ada is near your region'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.cyclone), findsOneWidget);
    final button = find.text('Turn on Disaster Mode');
    expect(button, findsOneWidget);

    await _tap(tester, button);
    expect((await store.getSettings()).disasterMode, isTrue);
    expect(find.text('Disaster Mode is on.'), findsOneWidget);
    expect(button, findsNothing);
  });

  testWidgets('other notifications have no disaster mode button', (
    tester,
  ) async {
    final store = _store();
    final rice = await store.createSupply({'name': 'Rice', 'quantity': 1});
    await store.deductStock(rice.id, 1);
    await _pump(tester, const NotificationsScreen());

    expect(find.text('Rice is out of stock'), findsOneWidget);
    expect(find.text('Turn on Disaster Mode'), findsNothing);
  });

  testWidgets('the region is chosen in Settings', (tester) async {
    final store = _store();
    await _pump(tester, const SettingsScreen());

    expect(
      find.text('Not set (alerts only for strong storms)'),
      findsOneWidget,
    );
    await _tap(tester, find.byKey(const ValueKey('setting-region')));
    expect(find.text('Select Region'), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('region-R7')));

    expect(find.text('Region VII (Central Visayas)'), findsOneWidget);
    expect((await store.getSettings()).region, 'R7');

    // Back to "not set".
    await _tap(tester, find.byKey(const ValueKey('setting-region')));
    await _tap(tester, find.byKey(const ValueKey('region-none')));
    expect((await store.getSettings()).region, isNull);
  });

  testWidgets('Readiness shows when storms were last checked', (tester) async {
    _store(online: false);
    await _pump(tester, const ReadinessScreen());

    expect(
      find.text('Typhoons not checked yet (needs internet)'),
      findsOneWidget,
    );
    expect(
      find.text('Set your region in Settings for alerts about nearby storms.'),
      findsOneWidget,
    );
    expect(
      find.text('Source: GDACS. Check PAGASA for official advisories.'),
      findsOneWidget,
    );

    // Back online with a region set; pull down to refresh.
    final online = _store();
    await online.updateSettings({'region': 'NCR'});
    await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();

    expect((await online.getTyphoonStatus()).checkedAt, _clock);
    expect(find.textContaining('Typhoons last checked:'), findsOneWidget);
    expect(
      find.text('Set your region in Settings for alerts about nearby storms.'),
      findsNothing,
    );
  });
}
