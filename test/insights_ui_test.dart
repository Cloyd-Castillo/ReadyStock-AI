import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_stock/api/api_service.dart';
import 'package:ready_stock/main.dart';
import 'package:ready_stock/screens/add_supply_screen.dart';
import 'package:ready_stock/screens/item_details_screen.dart';
import 'package:ready_stock/screens/settings_screen.dart';

import 'support/storage.dart';

LocalStore _freshStore() {
  final store = LocalStore(tutorialDoneStorage());
  ApiService.instance = store;
  return store;
}

Future<void> _pump(WidgetTester tester, Widget home) async {
  await tester.pumpWidget(MaterialApp(home: home));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  group('dashboard readiness card', () {
    testWidgets('asks for daily needs when none are set', (tester) async {
      final store = _freshStore();
      await store.createSupply({'name': 'Flashlight', 'quantity': 1});
      await tester.pumpWidget(const ReadyStockApp());
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('readiness-card')), findsOneWidget);
      expect(
        find.textContaining('Set the daily need per person'),
        findsOneWidget,
      );
    });

    testWidgets('shows the score and household', (tester) async {
      final store = _freshStore();
      await store.updateSettings({'household_size': 2, 'target_days': 3});
      await store.createSupply({
        'name': 'Water',
        'quantity': 3, // needs 6 -> 50%
        'unit': 'Bottles',
        'per_person_daily': 1,
      });
      await tester.pumpWidget(const ReadyStockApp());
      await tester.pumpAndSettle();

      expect(find.text('50%'), findsOneWidget);
      expect(find.textContaining('Not enough for 2 people'), findsOneWidget);
    });
  });

  testWidgets('settings saves household size', (tester) async {
    final store = _freshStore();
    await _pump(tester, const SettingsScreen());

    expect(find.text('4 people'), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('setting-household-size')));
    await tester.enterText(find.byKey(const ValueKey('number-input')), '6');
    await _tap(tester, find.text('OK'));

    expect(find.text('6 people'), findsOneWidget);
    expect((await store.getSettings()).householdSize, 6);
  });

  testWidgets('settings rejects an invalid household size', (tester) async {
    final store = _freshStore();
    await _pump(tester, const SettingsScreen());

    await _tap(tester, find.byKey(const ValueKey('setting-household-size')));
    await tester.enterText(find.byKey(const ValueKey('number-input')), '0');
    await _tap(tester, find.text('OK'));

    expect(find.text('Enter a whole number from 1 to 50.'), findsOneWidget);
    expect((await store.getSettings()).householdSize, 4);
  });

  testWidgets('add supply saves the daily need per person', (tester) async {
    final store = _freshStore();
    await _pump(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AddSupplyScreen()),
          ),
          child: const Text('open'),
        ),
      ),
    );
    await _tap(tester, find.text('open'));

    await tester.enterText(
      find.widgetWithText(TextFormField, 'e.g. Water'),
      'Rice',
    );
    await tester.enterText(
      find.byKey(const ValueKey('daily-need-field')),
      '0.5',
    );
    await _tap(tester, find.text('Save Item'));

    final saved = (await store.listSupplies()).single;
    expect(saved.name, 'Rice');
    expect(saved.perPersonDaily, 0.5);
  });

  group('item details forecast', () {
    testWidgets('shows days left and running-out label', (tester) async {
      final store = _freshStore();
      final water = await store.createSupply({
        'name': 'Water',
        'quantity': 10,
        'unit': 'Bottles',
      });
      final updated = await store.deductStock(water.id, 4); // 4 a day, 6 left
      await _pump(tester, ItemDetailsScreen(supply: updated));

      expect(find.text('About 4 Bottles a day'), findsOneWidget);
      expect(find.text('About 2 days'), findsOneWidget);
      expect(find.text('Running Out Soon'), findsOneWidget);
    });

    testWidgets('says when there is no usage yet', (tester) async {
      final store = _freshStore();
      final water = await store.createSupply({'name': 'Water', 'quantity': 5});
      await _pump(tester, ItemDetailsScreen(supply: water));

      expect(find.text('No usage yet'), findsNWidgets(2));
      expect(find.text('Running Out Soon'), findsNothing);
    });

    testWidgets('asks before an unusual deduction', (tester) async {
      final store = _freshStore();
      final water = await store.createSupply({
        'name': 'Water',
        'quantity': 100,
      });
      for (final amount in [1, 2, 1, 2, 1]) {
        await store.deductStock(water.id, amount);
      }
      await _pump(
        tester,
        ItemDetailsScreen(supply: await store.getSupply(water.id)),
      );

      await _tap(tester, find.text('Deduct Stock'));
      await tester.enterText(find.byType(TextField), '20');
      await _tap(tester, find.text('OK'));

      expect(find.text('Unusual amount'), findsOneWidget);
      await _tap(tester, find.text('Cancel'));
      expect((await store.getSupply(water.id)).quantity, 93);

      await _tap(tester, find.text('Deduct Stock'));
      await tester.enterText(find.byType(TextField), '20');
      await _tap(tester, find.text('OK'));
      await _tap(tester, find.text('Continue'));
      expect((await store.getSupply(water.id)).quantity, 73);
    });

    testWidgets('a usual deduction goes straight through', (tester) async {
      final store = _freshStore();
      final water = await store.createSupply({
        'name': 'Water',
        'quantity': 100,
      });
      for (final amount in [1, 2, 1, 2, 1]) {
        await store.deductStock(water.id, amount);
      }
      await _pump(
        tester,
        ItemDetailsScreen(supply: await store.getSupply(water.id)),
      );

      await _tap(tester, find.text('Deduct Stock'));
      await tester.enterText(find.byType(TextField), '2');
      await _tap(tester, find.text('OK'));

      expect(find.text('Unusual amount'), findsNothing);
      expect((await store.getSupply(water.id)).quantity, 91);
    });
  });
}
