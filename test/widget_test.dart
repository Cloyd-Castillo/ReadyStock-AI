import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_stock/api/api_service.dart';
import 'package:ready_stock/main.dart';

import 'support/storage.dart';

/// Fresh, empty in-memory store for each test (no phone storage needed).
LocalStore _freshStore() {
  final store = LocalStore(tutorialDoneStorage());
  ApiService.instance = store;
  return store;
}

Future<void> _addWater(LocalStore store) async {
  final water = await store.createSupply({
    'name': 'Drinking Water',
    'category': 'Food',
    'quantity': 5,
    'unit': 'Packs',
    'priority': 'Essential',
    'min_stock': 2,
    'expiry_date': '2099-01-15',
  });
  await store.deductStock(water.id, 4); // 1 left -> low stock
}

void main() {
  testWidgets('dashboard shows numbers from stored data', (tester) async {
    final store = _freshStore();
    await _addWater(store);

    await tester.pumpWidget(const ReadyStockApp());
    await tester.pumpAndSettle();

    expect(find.text('0/1 Ready!'), findsOneWidget);
    expect(find.text('Drinking Water is running low!'), findsOneWidget);
    expect(find.text('Used 4 Packs of Drinking Water'), findsOneWidget);
  });

  testWidgets('inventory lists stored supplies', (tester) async {
    final store = _freshStore();
    await _addWater(store);

    await tester.pumpWidget(const ReadyStockApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('nav-1')));
    await tester.pumpAndSettle();

    expect(find.text('Drinking Water'), findsOneWidget);
    expect(find.text('1 Packs | Exp: Jan 2099'), findsOneWidget);
    expect(find.text('Low Stock'), findsOneWidget);
  });

  testWidgets('empty inventory shows a hint', (tester) async {
    _freshStore();

    await tester.pumpWidget(const ReadyStockApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('nav-1')));
    await tester.pumpAndSettle();

    expect(find.text('No supplies yet. Tap + to add one.'), findsOneWidget);
  });
}
