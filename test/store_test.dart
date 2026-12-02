import 'package:flutter_test/flutter_test.dart';
import 'package:ready_stock/data/store.dart';

void main() {
  late MemoryStorage storage;
  late LocalStore store;
  final clock = DateTime(2026, 12, 2, 10, 0);

  LocalStore open() => LocalStore(storage, now: () => clock);

  setUp(() {
    storage = MemoryStorage();
    store = open();
  });

  Future<int> addWater() async {
    final s = await store.createSupply({
      'name': 'Water',
      'category': 'Food',
      'quantity': 5,
      'unit': 'Packs',
      'priority': 'Essential',
      'min_stock': 2,
    });
    return s.id;
  }

  test('stock status follows min stock', () async {
    final id = await addWater();
    expect((await store.deductStock(id, 3)).status, 'low');
    expect((await store.deductStock(id, 2)).status, 'out');
    expect((await store.addStock(id, 5)).status, 'available');
  });

  test(
    'deducting more than available is rejected and changes nothing',
    () async {
      final id = await addWater();
      expect(() => store.deductStock(id, 99), throwsA(isA<ApiException>()));
      expect((await store.getSupply(id)).quantity, 5);
    },
  );

  test('duplicate names are rejected case-insensitively', () async {
    await addWater();
    expect(
      () => store.createSupply({'name': 'WATER', 'quantity': 1}),
      throwsA(isA<ApiException>()),
    );
  });

  test('stock changes create history and notifications', () async {
    final id = await addWater();
    await store.deductStock(id, 3); // low
    await store.deductStock(id, 2); // out

    final history = await store.listHistory();
    expect(history.first.title, 'Used 2 Packs of Water');
    expect(history.length, 3);

    final types = (await store.listNotifications()).map((n) => n.type);
    expect(types, containsAll(['low', 'out']));
  });

  test('expired and soon-to-expire items notify once', () async {
    await store.createSupply({
      'name': 'Old Medicine',
      'quantity': 1,
      'expiry_date': '2026-11-01',
    });
    await store.createSupply({
      'name': 'Far Rice',
      'quantity': 1,
      'expiry_date': '2028-01-01',
    });
    await store.listNotifications();
    final again = await store.listNotifications();
    final expiry = again.where((n) => n.type == 'expiry').toList();
    expect(expiry.length, 1);
    expect(expiry.single.title, 'Old Medicine has expired');
  });

  test('data survives reopening the app', () async {
    await addWater();
    final reopened = open();
    expect((await reopened.listSupplies()).single.name, 'Water');
  });

  test('clear all data empties everything', () async {
    await addWater();
    await store.clearAllData();
    expect(await store.listSupplies(), isEmpty);
    expect(await store.listHistory(), isEmpty);
  });
}
