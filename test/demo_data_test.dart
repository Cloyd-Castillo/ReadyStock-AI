import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_stock/api/api_service.dart';
import 'package:ready_stock/screens/settings_screen.dart';

// D7: Settings > Load Demo Data puts the 90-day sample on the phone, moved
// so its last day is today.

Map<String, dynamic> _demo() =>
    jsonDecode(File(demoDataAsset).readAsStringSync()) as Map<String, dynamic>;

/// Demo day: 2027-01-15, well after the sample was made (2026-11-30).
final _today = DateTime(2027, 1, 15, 10);

LocalStore _store([MemoryStorage? storage]) =>
    LocalStore(storage ?? MemoryStorage(), now: () => _today);

void main() {
  group('loadDemoData', () {
    test('loads everything and moves it to end today', () async {
      final store = _store();
      final demo = _demo();
      expect(await store.loadDemoData(demo), 25);

      final supplies = await store.listSupplies();
      expect(supplies, hasLength(25));
      final history = await store.listHistory(limit: 5000);
      expect(history, hasLength((demo['usage_history'] as List).length));
      // The sample's last use was the day before its export; now it is
      // yesterday.
      final newest = history
          .map((h) => h.createdAt.toLocal())
          .reduce((a, b) => a.isAfter(b) ? a : b);
      expect(newest.isBefore(_today), isTrue);
      expect(_today.difference(newest).inHours, lessThan(48));

      // Expiry dates move by the same days: Powdered Milk was 12 days away.
      final milk = supplies.singleWhere((s) => s.name == 'Powdered Milk');
      expect(milk.expiryDate, '2027-01-27');

      final settings = await store.getSettings();
      expect(settings.householdSize, 5);
      expect(settings.targetDays, 3);
      expect(settings.disasterMode, isFalse);
    });

    test('forecasts and readiness work right away', () async {
      final store = _store();
      await store.loadDemoData(_demo());
      final water = (await store.listSupplies()).singleWhere(
        (s) => s.name == 'Drinking Water',
      );
      final insight = await store.getItemInsight(water.id);
      expect(insight.dailyUsage, greaterThan(1));
      expect(insight.daysLeft, isNotNull);
      final readiness = await store.getReadiness();
      expect(readiness.score, isNotNull);
      expect(readiness.items, isNotEmpty);
    });

    test('creates the usual notices', () async {
      final store = _store();
      await store.loadDemoData(_demo());
      await store.getDashboard(); // runs the expiry check
      final types = (await store.listNotifications()).map((n) => n.type);
      expect(types, contains('low'));
      expect(types, contains('expiry'));
    });

    test('replaces old data and keeps the language', () async {
      final store = _store();
      await store.updateSettings({'language': 'Filipino'});
      await store.createSupply({'name': 'Old item', 'quantity': 1});
      await store.loadDemoData(_demo());

      final names = (await store.listSupplies()).map((s) => s.name);
      expect(names, isNot(contains('Old item')));
      expect((await store.getSettings()).language, 'Filipino');
      final title = (await store.listHistory(limit: 1)).single.title;
      expect(title, startsWith('Gumamit'));
    });

    test('survives a restart', () async {
      final storage = MemoryStorage();
      await _store(storage).loadDemoData(_demo());
      final again = _store(storage);
      expect(await again.listSupplies(), hasLength(25));
      final created = await again.createSupply({
        'name': 'New item',
        'quantity': 1,
      });
      expect(created.id, 26);
    });

    test('two phones get different ids for the same items', () async {
      final a = _store();
      final b = _store();
      await a.loadDemoData(_demo());
      await b.loadDemoData(_demo());
      await a.beginHouseholdSync();
      await b.beginHouseholdSync();
      final uidsA = ((await a.nextSyncRequest())['supplies'] as List)
          .map((s) => s['uid'])
          .toSet();
      final uidsB = ((await b.nextSyncRequest())['supplies'] as List)
          .map((s) => s['uid'])
          .toSet();
      expect(uidsA.intersection(uidsB), isEmpty);
    });

    test('is refused while in a family household', () async {
      final store = _store();
      await store.saveSyncAccount({
        'server_url': 'http://192.168.1.10:3000',
        'email': 'ana@example.com',
        'name': 'Ana',
        'household': {
          'name': 'Santos',
          'invite_code': 'ABC234',
          'role': 'owner',
        },
      });
      await store.createSupply({'name': 'Rice', 'quantity': 2});
      await expectLater(
        store.loadDemoData(_demo()),
        throwsA(isA<ApiException>()),
      );
      expect(await store.listSupplies(), hasLength(1));
    });

    test('rejects something that is not a backup', () async {
      await expectLater(
        _store().loadDemoData({'hello': 'world'}),
        throwsA(isA<ApiException>()),
      );
    });
  });

  testWidgets('Settings loads the demo data after asking', (tester) async {
    final store = _store();
    ApiService.instance = store;
    tester.view.physicalSize = const Size(1200, 4800);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const ValueKey('setting-demo')));
    await tester.tap(find.byKey(const ValueKey('setting-demo')));
    await tester.pumpAndSettle();
    expect(find.text('Load demo data?'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('demo-confirm')));
    await tester.pumpAndSettle();
    // The asset is read through the platform channel, outside fake time.
    await tester.runAsync(() async {
      for (var i = 0; i < 100 && (await store.listSupplies()).isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    await tester.pumpAndSettle();
    expect(find.text('Demo data loaded: 25 supplies.'), findsOneWidget);
    expect(await store.listSupplies(), hasLength(25));
    // The household size card shows the demo's 5 people.
    expect(find.textContaining('5'), findsWidgets);
  });
}
