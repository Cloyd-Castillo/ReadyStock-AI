import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_stock/api/api_service.dart';
import 'package:ready_stock/main.dart';
import 'package:ready_stock/screens/item_details_screen.dart';
import 'package:ready_stock/screens/readiness_screen.dart';

final _clock = DateTime(2026, 12, 10, 12);

LocalStore _freshStore() {
  final store = LocalStore(MemoryStorage(), now: () => _clock);
  ApiService.instance = store;
  return store;
}

/// A tall screen so every section of the list is built.
void _tallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 7200);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Future<void> _pumpScreen(WidgetTester tester) async {
  _tallScreen(tester);
  await tester.pumpWidget(const MaterialApp(home: ReadinessScreen()));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<int> _add(
  LocalStore store,
  String name, {
  required int quantity,
  String unit = 'Packs',
  String priority = 'Essential',
  num? perPersonDaily,
  String? expiry,
}) async {
  final supply = await store.createSupply({
    'name': name,
    'quantity': quantity,
    'unit': unit,
    'priority': priority,
    'per_person_daily': ?perPersonDaily,
    'expiry_date': ?expiry,
  });
  return supply.id;
}

void main() {
  testWidgets('dashboard card opens the screen and reloads on return', (
    tester,
  ) async {
    final store = _freshStore();
    await _add(store, 'Water', quantity: 12, perPersonDaily: 1);
    _tallScreen(tester);
    await tester.pumpWidget(const ReadyStockApp());
    await tester.pumpAndSettle();

    await _tap(tester, find.byKey(const ValueKey('readiness-card')));
    expect(find.byType(ReadinessScreen), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);

    await _tap(tester, find.byKey(const ValueKey('readiness-disaster-mode')));
    expect((await store.getSettings()).disasterMode, isTrue);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(ReadinessScreen), findsNothing);
    expect(find.text('Disaster mode is on'), findsOneWidget);
  });

  testWidgets('without daily needs it explains how to get a score', (
    tester,
  ) async {
    final store = _freshStore();
    await _add(store, 'Flashlight', quantity: 1);
    await _pumpScreen(tester);

    expect(find.text('--'), findsOneWidget);
    expect(find.textContaining('to see how ready you are'), findsOneWidget);
    expect(find.textContaining('to see what to buy'), findsOneWidget);
    expect(find.byKey(const ValueKey('section-rations')), findsNothing);
  });

  testWidgets('restock list puts higher priority first', (tester) async {
    final store = _freshStore();
    await store.updateSettings({'household_size': 2, 'target_days': 3});
    // Needs 6 each. Water is short 3, Batteries short 5.
    await _add(
      store,
      'Batteries',
      quantity: 1,
      priority: 'Others',
      perPersonDaily: 1,
    );
    await _add(store, 'Water', quantity: 3, perPersonDaily: 1);
    await _pumpScreen(tester);

    // (3 * 0.5 + 1 * 1/6) / 4 = 41.7%
    expect(find.text('42%'), findsOneWidget);
    expect(find.text('Below 70%. Restock the items below.'), findsOneWidget);

    expect(find.text('Buy 3'), findsOneWidget);
    expect(find.text('Buy 5'), findsOneWidget);
    expect(find.text('Have 3, need 6 Packs'), findsOneWidget);
    final waterY = tester.getTopLeft(find.text('Buy 3')).dy;
    final batteriesY = tester.getTopLeft(find.text('Buy 5')).dy;
    expect(waterY, lessThan(batteriesY));
  });

  testWidgets('shows urgent items and days left', (tester) async {
    final store = _freshStore();
    final rice = await _add(store, 'Rice', quantity: 10);
    await store.deductStock(rice, 4); // 4 a day, 6 left -> 1.5 days
    await _add(store, 'Candles', quantity: 5);
    await _pumpScreen(tester);

    expect(find.byKey(const ValueKey('section-urgent')), findsOneWidget);
    // Once in Most Urgent, once in Days Left.
    expect(find.text('About 2 days'), findsNWidgets(2));
    expect(find.text('No usage yet'), findsNWidgets(2));
    expect(find.text('About 4 Packs a day'), findsOneWidget);
  });

  testWidgets('disaster mode shows a ration plan', (tester) async {
    final store = _freshStore();
    final rice = await _add(store, 'Rice', quantity: 10);
    await store.deductStock(rice, 4); // 6 left, lasts 1.5 of 3 days
    await _pumpScreen(tester);

    expect(find.byKey(const ValueKey('section-rations')), findsNothing);
    await _tap(tester, find.byKey(const ValueKey('readiness-disaster-mode')));

    expect(find.byKey(const ValueKey('section-rations')), findsOneWidget);
    expect(find.text('Use 2 Packs a day'), findsOneWidget);
  });

  testWidgets('disaster mode says when everything lasts', (tester) async {
    final store = _freshStore();
    await store.updateSettings({'disaster_mode': true});
    await _add(store, 'Water', quantity: 20);
    await _pumpScreen(tester);

    expect(find.text('Everything should last 3 days.'), findsOneWidget);
  });

  testWidgets('lists items to use first before they expire', (tester) async {
    final store = _freshStore();
    final bread = await _add(
      store,
      'Bread',
      quantity: 10,
      unit: 'Bottles',
      expiry: '2026-12-15',
    );
    await store.deductStock(bread, 1); // 9 left, 1 a day, 5 days to expiry
    await _pumpScreen(tester);

    expect(find.byKey(const ValueKey('section-waste')), findsOneWidget);
    expect(find.text('Expires in 5 days'), findsOneWidget);
    expect(find.text('4 Bottles may go to waste'), findsOneWidget);
  });

  testWidgets('tapping an item opens its details', (tester) async {
    final store = _freshStore();
    await _add(store, 'Candles', quantity: 5);
    await _pumpScreen(tester);

    await _tap(tester, find.text('Candles'));
    expect(find.byType(ItemDetailsScreen), findsOneWidget);
  });
}
