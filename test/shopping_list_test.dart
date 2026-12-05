import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ready_stock/data/insights.dart';
import 'package:ready_stock/data/store.dart';
import 'package:ready_stock/models/models.dart';
import 'package:ready_stock/utils/shopping_text.dart';

void main() {
  late MemoryStorage storage;
  late LocalStore store;

  LocalStore open() =>
      LocalStore(storage, now: () => DateTime(2026, 12, 10, 12));

  setUp(() async {
    storage = MemoryStorage();
    store = open();
    await store.updateSettings({'household_size': 2, 'target_days': 3});
  });

  /// Needs 6 (2 people x 1 a day x 3 days).
  Future<int> addNeed(
    String name,
    int quantity, {
    String priority = 'Essential',
  }) async {
    final s = await store.createSupply({
      'name': name,
      'quantity': quantity,
      'unit': 'Bottles',
      'priority': priority,
      'per_person_daily': 1,
    });
    return s.id;
  }

  group('getShoppingList', () {
    test('restock items first, then items the user added', () async {
      final water = await addNeed('Water', 2);
      await store.addShoppingItem({'name': 'AA Batteries', 'quantity': 4});
      final list = await store.getShoppingList();

      expect(list.map((i) => i.name), ['Water', 'AA Batteries']);
      final first = list.first;
      expect(first.supplyId, water);
      expect(first.isManual, isFalse);
      expect(first.amount, 4);
      expect(first.unit, 'Bottles');
      expect(first.have, 2);
      expect(first.need, 6);
      expect(first.checked, isFalse);
      expect(first.key, 'supply-$water');
      expect(list.last.isManual, isTrue);
      expect(list.last.amount, 4);
    });

    test('empty when nothing is short and nothing was added', () async {
      await addNeed('Water', 10);
      expect(await store.getShoppingList(), isEmpty);
    });

    test('rounds fractional shortfalls up to whole units', () async {
      await store.createSupply({
        'name': 'Rice',
        'quantity': 1,
        'per_person_daily': 0.3, // needs 1.8
      });
      expect((await store.getShoppingList()).single.amount, 1);
      await store.updateSettings({'household_size': 3}); // needs 2.7
      expect((await store.getShoppingList()).single.amount, 2);
    });
  });

  group('addShoppingItem', () {
    test('trims the name and accepts a numeric string quantity', () async {
      final item = await store.addShoppingItem({
        'name': '  Candles  ',
        'quantity': '3',
      });
      expect(item.name, 'Candles');
      expect(item.amount, 3);
      expect(item.checked, isFalse);
    });

    test('quantity is optional', () async {
      final a = await store.addShoppingItem({'name': 'Matches'});
      final b = await store.addShoppingItem({'name': 'Rope', 'quantity': ''});
      expect(a.amount, isNull);
      expect(b.amount, isNull);
    });

    test('rejects a missing or too long name', () async {
      for (final name in [null, '', '   ', 'x' * 101]) {
        await expectLater(
          store.addShoppingItem({'name': name}),
          throwsA(isA<ApiException>()),
        );
      }
    });

    test('rejects a bad quantity', () async {
      for (final quantity in [0, -1, 'abc', 1.5, 1000001]) {
        await expectLater(
          store.addShoppingItem({'name': 'Rope', 'quantity': quantity}),
          throwsA(isA<ApiException>()),
        );
      }
    });
  });

  group('check-off', () {
    test('ticks are saved for both kinds of items', () async {
      final water = await addNeed('Water', 2);
      final rope = await store.addShoppingItem({'name': 'Rope'});
      await store.setShoppingChecked('supply-$water', true);
      await store.setShoppingChecked(rope.key, true);

      final reopened = await open().getShoppingList();
      expect(reopened.every((i) => i.checked), isTrue);

      await store.setShoppingChecked(rope.key, false);
      final list = await store.getShoppingList();
      expect(list.firstWhere((i) => i.isManual).checked, isFalse);
    });

    test('a tick is dropped once the item is restocked', () async {
      final water = await addNeed('Water', 2);
      await store.setShoppingChecked('supply-$water', true);

      await store.addStock(water, 10); // 12, no longer short
      expect(await store.getShoppingList(), isEmpty);

      await store.deductStock(water, 10); // short again
      final list = await store.getShoppingList();
      expect(list.single.checked, isFalse);
    });

    test('rejects items that are not on the list', () async {
      final full = await addNeed('Water', 10);
      for (final key in ['supply-$full', 'supply-999', 'manual-1', 'x']) {
        await expectLater(
          store.setShoppingChecked(key, true),
          throwsA(isA<ApiException>()),
        );
      }
    });
  });

  group('removing', () {
    test('removes one item the user added', () async {
      final rope = await store.addShoppingItem({'name': 'Rope'});
      await store.addShoppingItem({'name': 'Tape'});
      await store.removeShoppingItem(rope.manualId!);
      expect((await store.getShoppingList()).map((i) => i.name), ['Tape']);
      await expectLater(
        store.removeShoppingItem(rope.manualId!),
        throwsA(isA<ApiException>()),
      );
    });

    test('clear checked removes only ticked items the user added', () async {
      final water = await addNeed('Water', 2);
      final rope = await store.addShoppingItem({'name': 'Rope'});
      await store.addShoppingItem({'name': 'Tape'});
      await store.setShoppingChecked(rope.key, true);
      await store.setShoppingChecked('supply-$water', true);

      await store.clearCheckedShopping();
      final list = await store.getShoppingList();
      expect(list.map((i) => i.name), ['Water', 'Tape']);
      expect(list.first.checked, isTrue);
    });
  });

  test('backup includes the list and clearing all data empties it', () async {
    await store.addShoppingItem({'name': 'Rope'});
    final backup = await store.getBackup();
    expect((backup['shopping_list'] as List).single['name'], 'Rope');

    await store.clearAllData();
    expect(await store.getShoppingList(), isEmpty);
    final again = await store.addShoppingItem({'name': 'Tape'});
    expect(again.manualId, 1);
  });

  test('older saved data without a shopping list still loads', () async {
    storage = MemoryStorage();
    await storage.write(
      jsonEncode({
        'supplies': [],
        'history': [],
        'notifications': [],
        'settings': {},
        'next_supply_id': 1,
        'next_history_id': 1,
        'next_notification_id': 1,
      }),
    );
    store = open();
    expect(await store.getShoppingList(), isEmpty);
    expect((await store.addShoppingItem({'name': 'Rope'})).manualId, 1);
  });

  group('wholeUnits', () {
    test('rounds up but ignores floating point noise', () {
      expect(wholeUnits(3.0000000000000004), 3);
      expect(wholeUnits(2.1), 3);
      expect(wholeUnits(0), 0);
      expect(wholeUnits(-2), 0);
    });
  });

  group('shoppingListText', () {
    test('lists only what is still to buy', () {
      const items = [
        ShoppingItem(
          supplyId: 1,
          name: 'Water',
          amount: 3,
          unit: 'Bottles',
          checked: false,
        ),
        ShoppingItem(manualId: 1, name: 'Batteries', amount: 4, checked: false),
        ShoppingItem(manualId: 2, name: 'Rope', checked: false),
        ShoppingItem(manualId: 3, name: 'Tape', checked: true),
      ];
      expect(
        shoppingListText(items),
        'ReadyStock shopping list\n'
        '- Water: 3 Bottles\n'
        '- Batteries: 4\n'
        '- Rope',
      );
    });

    test('null when everything is ticked off', () {
      expect(shoppingListText([]), isNull);
      expect(
        shoppingListText(const [
          ShoppingItem(manualId: 1, name: 'Rope', checked: true),
        ]),
        isNull,
      );
    });
  });
}
