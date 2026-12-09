import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ready_stock/data/store.dart';

void main() {
  late MemoryStorage storage;
  late LocalStore store;
  late DateTime clock;

  LocalStore open() => LocalStore(storage, now: () => clock);

  setUp(() {
    storage = MemoryStorage();
    clock = DateTime(2026, 12, 10, 10);
    store = open();
  });

  void advanceDays(int days) => clock = clock.add(Duration(days: days));

  Future<int> add(
    String name, {
    int quantity = 10,
    String priority = 'Essential',
    num? perPersonDaily,
    String? expiry,
    String category = 'Food',
  }) async {
    final s = await store.createSupply({
      'name': name,
      'category': category,
      'quantity': quantity,
      'unit': 'Packs',
      'priority': priority,
      'per_person_daily': ?perPersonDaily,
      'expiry_date': ?expiry,
    });
    return s.id;
  }

  Future<List<Map<String, dynamic>>> historyRows() async =>
      List<Map<String, dynamic>>.from(
        (await store.getBackup())['usage_history'] as List,
      );

  group('history source', () {
    test('marks initial stock, edits, and real adjustments', () async {
      final id = await add('Water');
      await store.updateSupply(id, {'quantity': 8});
      await store.deductStock(id, 1);
      await store.addStock(id, 3);
      final sources = (await historyRows()).map((h) => h['source']).toList();
      expect(sources, ['create', 'edit', 'adjust', 'adjust']);
    });

    test('forecast ignores initial stock and quantity edits', () async {
      final id = await add('Water', quantity: 20);
      await store.updateSupply(id, {'quantity': 10}); // logged as used 10
      final insight = await store.getItemInsight(id);
      expect(insight.dailyUsage, 0);
      expect(insight.daysLeft, isNull);
    });

    test('old history rows without a source count as deductions', () async {
      storage.value = jsonEncode({
        'supplies': [
          {
            'id': 1,
            'name': 'Rice',
            'category': 'Food',
            'quantity': 6,
            'unit': 'Packs',
            'priority': 'Essential',
            'min_stock': null,
            'expiry_date': null,
            'notes': '',
            'icon': 'rice',
            'created_at': '2026-12-09T00:00:00.000Z',
            'updated_at': '2026-12-09T00:00:00.000Z',
          },
        ],
        'history': [
          {
            'id': 1,
            'supply_id': 1,
            'supply_name': 'Rice',
            'type': 'used',
            'amount': 3,
            'unit': 'Packs',
            'title': 'Used 3 Packs of Rice',
            'created_at': clock
                .subtract(const Duration(hours: 1))
                .toUtc()
                .toIso8601String(),
          },
        ],
        'settings': {'notifications_enabled': true, 'language': 'English'},
        'next_supply_id': 2,
        'next_history_id': 2,
      });
      final insight = await open().getItemInsight(1);
      expect(insight.dailyUsage, 3);
      expect(insight.daysLeft, 2);
    });
  });

  test('days left comes from average daily deductions', () async {
    final id = await add('Water', quantity: 20);
    for (var day = 0; day < 3; day++) {
      if (day > 0) advanceDays(1);
      await store.deductStock(id, 2);
    }
    // 6 used over 3 days = 2 per day; 14 left = 7 days.
    final insight = await store.getItemInsight(id);
    expect(insight.dailyUsage, closeTo(2, 1e-9));
    expect(insight.daysLeft, closeTo(7, 1e-9));
    expect(insight.forecastLow, isFalse);
  });

  group('daily need per person', () {
    test('is saved, parsed from text, and can be cleared', () async {
      final id = await add('Water', perPersonDaily: 2);
      expect((await store.getSupply(id)).perPersonDaily, 2);
      await store.updateSupply(id, {'per_person_daily': '1.5'});
      expect((await store.getSupply(id)).perPersonDaily, 1.5);
      await store.updateSupply(id, {'per_person_daily': ''});
      expect((await store.getSupply(id)).perPersonDaily, isNull);
    });

    test('rejects zero, negative, and non-numbers', () async {
      for (final bad in [0, -1, 'abc', 5000]) {
        expect(
          () => store.createSupply({
            'name': 'Bad $bad',
            'quantity': 1,
            'per_person_daily': bad,
          }),
          throwsA(isA<ApiException>()),
        );
      }
    });
  });

  group('settings', () {
    test('defaults when nothing is saved', () async {
      final s = await store.getSettings();
      expect(s.householdSize, 4);
      expect(s.targetDays, 3);
      expect(s.disasterMode, isFalse);
      expect(s.tutorialVersionDone, 0);
    });

    test('old saved settings still load with defaults', () async {
      storage.value = jsonEncode({
        'settings': {'notifications_enabled': false, 'language': 'Filipino'},
      });
      final s = await open().getSettings();
      expect(s.language, 'Filipino');
      expect(s.notificationsEnabled, isFalse);
      expect(s.householdSize, 4);
      expect(s.targetDays, 3);
    });

    test('updates, persists, and exports new settings', () async {
      await store.updateSettings({
        'household_size': 5,
        'target_days': 7,
        'disaster_mode': true,
        'tutorial_version_done': 1,
      });
      final s = await open().getSettings();
      expect(s.householdSize, 5);
      expect(s.targetDays, 7);
      expect(s.disasterMode, isTrue);
      expect(s.tutorialVersionDone, 1);
      final backup = (await store.getBackup())['settings'] as Map;
      expect(backup['household_size'], 5);
      expect(backup['disaster_mode'], isTrue);
    });

    test('rejects out-of-range values', () async {
      for (final patch in [
        {'household_size': 0},
        {'household_size': 51},
        {'target_days': 31},
        {'disaster_mode': 'yes'},
        {'tutorial_version_done': -1},
      ]) {
        expect(() => store.updateSettings(patch), throwsA(isA<ApiException>()));
      }
      expect((await store.getSettings()).householdSize, 4);
    });
  });

  group('readiness', () {
    test('null score until an item has a daily need', () async {
      await add('Flashlight', category: 'Tools');
      final r = await store.getReadiness();
      expect(r.score, isNull);
      expect(r.warning, isFalse);
    });

    test('weights coverage by priority and lists restock needs', () async {
      await store.updateSettings({'household_size': 2, 'target_days': 3});
      // Need = 2 people x 1 a day x 3 days = 6 each.
      await add('Water', quantity: 3, perPersonDaily: 1); // Essential, 50%
      await add(
        'Rice',
        quantity: 10,
        perPersonDaily: 1,
        priority: 'Important',
      ); // 100%
      await add('Flashlight', category: 'Tools'); // not counted
      final r = await store.getReadiness();
      expect(r.score, closeTo(100 * (3 * 0.5 + 2 * 1) / 5, 1e-9)); // 70
      expect(r.warning, isFalse);
      expect(r.restock.map((i) => i.name), ['Water']);
      expect(r.restock.single.shortfall, 3);
      expect(r.items.length, 3);
    });

    test('expired stock counts as empty and needs restocking', () async {
      await add(
        'Old Water',
        quantity: 50,
        perPersonDaily: 1,
        expiry: '2026-12-01',
      );
      final r = await store.getReadiness();
      expect(r.score, 0);
      expect(r.warning, isTrue);
      expect(r.restock.single.isExpired, isTrue);
    });

    test('restock list puts higher priority first', () async {
      await add('Candles', quantity: 1, perPersonDaily: 1, priority: 'Others');
      await add('Water', quantity: 5, perPersonDaily: 1);
      await add('Rice', quantity: 1, perPersonDaily: 1, priority: 'Important');
      final r = await store.getReadiness();
      expect(r.restock.map((i) => i.name), ['Water', 'Rice', 'Candles']);
    });

    test('disaster mode suggests daily rations', () async {
      final id = await add('Water', quantity: 6);
      await store.deductStock(id, 2); // 2 a day, 4 left = 2 days
      var r = await store.getReadiness();
      expect(r.rations, isEmpty);
      expect(r.items.single.rationPerDay, isNull);

      await store.updateSettings({'disaster_mode': true});
      r = await store.getReadiness();
      expect(r.rations.single.name, 'Water');
      expect(r.rations.single.rationPerDay, 1); // 4 units over 3 days
    });
  });

  group('agent notifications', () {
    Future<List<String>> types() async =>
        (await store.listNotifications()).map((n) => n.type).toList();

    test('alerts about at most 3 urgent items a day', () async {
      for (final name in ['A', 'B', 'C', 'D']) {
        final id = await add(name);
        await store.deductStock(id, 8); // 8 a day, 2 left
      }
      expect((await types()).where((t) => t == 'forecast').length, 3);
      expect((await types()).where((t) => t == 'forecast').length, 3);

      advanceDays(1);
      expect((await types()).where((t) => t == 'forecast').length, 6);
    });

    test('forecast message names the item and usage', () async {
      final id = await add('Water');
      await store.deductStock(id, 8);
      final n = (await store.listNotifications()).firstWhere(
        (n) => n.type == 'forecast',
      );
      expect(n.title, 'Water may run out in less than a day');
      expect(n.message, 'You use about 8 Packs a day. Restock soon.');
    });

    test('no forecast for items already out or not urgent', () async {
      final out = await add('Out');
      await store.deductStock(out, 10);
      final slow = await add('Slow', quantity: 100);
      await store.deductStock(slow, 1);
      expect(await types(), isNot(contains('forecast')));
    });

    test('respects the notifications setting', () async {
      await store.updateSettings({'notifications_enabled': false});
      final id = await add('Water');
      await store.deductStock(id, 8);
      expect(await types(), isEmpty);
    });

    test('warns once about stock that will expire unused', () async {
      final id = await add('Bread', expiry: '2026-12-15'); // 5 days left
      await store.deductStock(id, 1); // 1 a day, 9 left -> 4 wasted
      final waste = (await store.listNotifications())
          .where((n) => n.type == 'waste')
          .toList();
      expect(waste.single.title, 'Use Bread first');
      expect(waste.single.message, startsWith('About 4 Packs'));
      final again = await store.listNotifications();
      expect(again.where((n) => n.type == 'waste').length, 1);
    });
  });

  group('unusual deductions', () {
    test('needs 5 past deductions before judging', () async {
      final id = await add('Water', quantity: 100);
      for (final amount in [1, 2, 1, 2]) {
        await store.deductStock(id, amount);
      }
      expect(await store.isUnusualDeduction(id, 50), isFalse);
    });

    test('flags amounts far from the usual', () async {
      final id = await add('Water', quantity: 100);
      for (final amount in [1, 2, 1, 2, 1]) {
        await store.deductStock(id, amount);
      }
      expect(await store.isUnusualDeduction(id, 20), isTrue);
      expect(await store.isUnusualDeduction(id, 2), isFalse);
    });

    test('unknown supply is an error', () async {
      expect(
        () => store.isUnusualDeduction(999, 1),
        throwsA(isA<ApiException>()),
      );
    });
  });
}
