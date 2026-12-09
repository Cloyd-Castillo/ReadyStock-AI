import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_stock/api/api_service.dart';
import 'package:ready_stock/main.dart';
import 'package:ready_stock/screens/tutorial/tutorial_controller.dart';
import 'package:ready_stock/utils/help_content.dart';
import 'package:ready_stock/utils/format.dart';
import 'package:ready_stock/utils/strings.dart';

import 'support/storage.dart';

/// Placeholders like {name} in [text].
Set<String> _placeholders(String text) =>
    RegExp(r'\{(\w+)\}').allMatches(text).map((m) => m.group(1)!).toSet();

/// Dart source of lib/, without the string tables themselves.
String _librarySource() {
  final buffer = StringBuffer();
  for (final entity in Directory('lib').listSync(recursive: true)) {
    final path = entity.path.replaceAll(r'\', '/');
    if (entity is File &&
        path.endsWith('.dart') &&
        !path.endsWith('utils/strings.dart') &&
        !path.endsWith('utils/help_content.dart')) {
      buffer.writeln(entity.readAsStringSync());
    }
  }
  return buffer.toString();
}

/// Tutorial step text: `tutorial.<step id>.title` / `.body` / `.doing`.
final _stepKey = RegExp(r'^tutorial\.(\w+)\.(title|body|doing)$');

/// Keys built at runtime ('month.$n', 'label.$value', plural forms, help
/// sections, tutorial steps).
bool _builtAtRuntime(String key) =>
    key.startsWith('month.') ||
    key.startsWith('label.') ||
    key.startsWith('help.section.') ||
    _stepKey.hasMatch(key) ||
    key.endsWith('.one') ||
    key.endsWith('.other');

void main() {
  tearDown(() => setAppLanguage(english));

  group('string table', () {
    test('every entry has English and Filipino text', () {
      for (final MapEntry(:key, :value) in appStrings.entries) {
        expect(value.$1.trim(), isNotEmpty, reason: '$key English');
        expect(value.$2.trim(), isNotEmpty, reason: '$key Filipino');
      }
    });

    test('both languages use the same placeholders', () {
      for (final MapEntry(:key, :value) in appStrings.entries) {
        expect(_placeholders(value.$2), _placeholders(value.$1), reason: key);
      }
    });

    test('plural keys come in pairs', () {
      for (final key in appStrings.keys) {
        if (key.endsWith('.one')) {
          final base = key.substring(0, key.length - 4);
          expect(appStrings.containsKey('$base.other'), isTrue, reason: key);
        }
      }
    });

    test('every key used in lib/ exists', () {
      final source = _librarySource();
      final literal = RegExp(r"'([a-z]+(?:\.[A-Za-z0-9]+)+)'");
      final used = literal
          .allMatches(source)
          .map((m) => m.group(1)!)
          .where((k) => !k.endsWith('.dart'));
      final plural = RegExp(r"trCount\(\s*'([^']+)'");
      final counted = plural.allMatches(source).map((m) => m.group(1)!).toSet();
      for (final key in used) {
        if (counted.contains(key)) {
          expect(appStrings, contains('$key.one'), reason: key);
          expect(appStrings, contains('$key.other'), reason: key);
        } else {
          expect(appStrings, contains(key), reason: key);
        }
      }
    });

    test('every key in the table is used', () {
      final source = _librarySource();
      final unused = appStrings.keys.where(
        (key) => !_builtAtRuntime(key) && !source.contains("'$key'"),
      );
      expect(unused, isEmpty);
    });

    test('months, categories, units, priorities and languages have labels', () {
      for (var m = 1; m <= 12; m++) {
        expect(appStrings, contains('month.$m'));
      }
      for (final value in [
        ...LocalStore.categories,
        ...LocalStore.units,
        ...LocalStore.priorities,
        ...LocalStore.languages,
        'All',
      ]) {
        expect(appStrings, contains('label.$value'), reason: value);
      }
    });

    test('every tutorial step and replay section has text', () {
      for (final step in tutorialSteps) {
        expect(appStrings, contains('tutorial.${step.id}.title'));
        expect(appStrings, contains('tutorial.${step.id}.body'));
        if (step.kind == TutorialStepKind.action) {
          expect(appStrings, contains('tutorial.${step.id}.doing'));
        }
      }
      for (final section in replaySections) {
        expect(appStrings, contains('help.section.$section'));
      }
      final ids = tutorialSteps.map((s) => s.id).toSet();
      for (final key in appStrings.keys) {
        final match = _stepKey.firstMatch(key);
        if (match != null) expect(ids, contains(match.group(1)), reason: key);
      }
    });
  });

  group('help text', () {
    test('every guide and problem has both languages', () {
      final keys = [
        for (final id in helpGuides) ...['guide.$id.title', 'guide.$id.body'],
        for (final id in helpFaqs) ...['faq.$id.q', 'faq.$id.a'],
      ];
      for (final key in keys) {
        expect(helpStrings, contains(key));
        final (en, fil) = helpStrings[key]!;
        expect(en.trim(), isNotEmpty, reason: '$key English');
        expect(fil.trim(), isNotEmpty, reason: '$key Filipino');
        expect(_placeholders(fil), _placeholders(en), reason: key);
      }
      expect(helpStrings.length, keys.length, reason: 'no orphan help text');
    });

    test('help keys do not clash with the app table', () {
      for (final key in helpStrings.keys) {
        expect(appStrings.containsKey(key), isFalse, reason: key);
      }
    });

    test('tr reads help text in the current language', () {
      expect(tr('guide.history.title'), 'Usage history');
      setAppLanguage(filipino);
      expect(tr('guide.history.title'), 'Kasaysayan ng paggamit');
    });
  });

  group('helpers', () {
    test('tr fills placeholders in the current language', () {
      expect(tr('dash.ready', {'ready': 2, 'total': 5}), '2/5 Ready!');
      setAppLanguage(filipino);
      expect(tr('dash.ready', {'ready': 2, 'total': 5}), '2/5 Handa na!');
    });

    test('trCount picks the plural form', () {
      expect(trCount('count.days', 1), '1 day');
      expect(trCount('count.days', 3), '3 days');
      setAppLanguage(filipino);
      expect(trCount('count.days', 3), '3 araw');
    });

    test('trLabel translates stored values and keeps unknown ones', () {
      setAppLanguage(filipino);
      expect(trLabel('Bottles'), 'Bote');
      expect(trLabel('Food'), 'Pagkain');
      expect(trLabel('Something Else'), 'Something Else');
    });

    test('unknown settings values fall back to English', () {
      setAppLanguage('Klingon');
      expect(appLanguage.value, english);
    });

    test('listeners hear about changes only', () {
      var calls = 0;
      void listener() => calls++;
      appLanguage.addListener(listener);
      setAppLanguage(filipino);
      setAppLanguage(filipino);
      setAppLanguage(english);
      appLanguage.removeListener(listener);
      setAppLanguage(filipino);
      expect(calls, 2);
    });

    test('dates use Filipino month names and words', () {
      setAppLanguage(filipino);
      final now = DateTime(2026, 12, 10, 12);
      expect(
        formatTimestamp(DateTime(2026, 12, 10, 9, 5), now: now),
        'Ngayon, 9:05 AM',
      );
      expect(formatLongDate('2027-01-15'), 'Ene 15, 2027');
    });
  });

  group('store writes in the saved language', () {
    late LocalStore store;

    setUp(() async {
      store = LocalStore(
        MemoryStorage(),
        now: () => DateTime(2026, 12, 10, 12),
      );
      await store.updateSettings({'language': filipino});
    });

    test('notifications, history and labels', () async {
      final water = await store.createSupply({
        'name': 'Tubig',
        'quantity': 2,
        'unit': 'Bottles',
      });
      await store.deductStock(water.id, 2);

      final note = (await store.listNotifications()).first;
      expect(note.title, 'Ubos na ang Tubig');
      final history = await store.listHistory();
      expect(history.first.title, 'Gumamit ng 2 Bote ng Tubig');
      expect((await store.getSupply(water.id)).quantityLabel, '0 Bote');
    });

    test('errors shown to the user', () async {
      final water = await store.createSupply({'name': 'Tubig', 'quantity': 1});
      await expectLater(
        store.deductStock(water.id, 5),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Kulang ang stock: 1 na lang ang mayroon.',
          ),
        ),
      );
    });
  });

  testWidgets('switching language updates open screens', (tester) async {
    tester.view.physicalSize = const Size(1200, 7200);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    ApiService.instance = LocalStore(tutorialDoneStorage());
    await tester.pumpWidget(const ReadyStockApp());
    await tester.pumpAndSettle();
    expect(find.text('Recent Activity'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('nav-4')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Language').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Filipino'));
    await tester.pumpAndSettle();

    expect(appLanguage.value, filipino);
    expect(find.text('Wika'), findsWidgets);
    expect(find.text('Bilang ng Tao sa Bahay'), findsOneWidget);
    expect((await ApiService.instance.getSettings()).language, filipino);

    await tester.tap(find.byKey(const ValueKey('nav-0')));
    await tester.pumpAndSettle();
    expect(find.text('Mga Huling Ginawa'), findsOneWidget);
  });

  testWidgets('every screen renders in Filipino on a phone screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1233, 2673); // 411 x 891
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final store = LocalStore(tutorialDoneStorage());
    ApiService.instance = store;
    await store.updateSettings({
      'language': filipino,
      'household_size': 2,
      'disaster_mode': true,
    });
    final water = await store.createSupply({
      'name': 'Tubig',
      'quantity': 10,
      'unit': 'Bottles',
      'icon': 'water',
      'priority': 'Essential',
      'per_person_daily': 1,
      'min_stock': 8,
      'expiry_date': '2027-01-15',
    });
    await store.deductStock(water.id, 4);
    await store.addShoppingItem({'name': 'Baterya', 'quantity': 4});
    setAppLanguage(filipino);

    await tester.pumpWidget(const ReadyStockApp());
    await tester.pumpAndSettle();
    expect(find.text('Mga Huling Ginawa'), findsOneWidget);

    // Readiness screen, then back.
    await tester.ensureVisible(find.byKey(const ValueKey('readiness-card')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('readiness-card')));
    await tester.pumpAndSettle();
    expect(find.text('Kahandaan'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Ilang Araw Pa'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Listahan ng Bibilhin'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Every tab.
    for (final (tab, title) in [
      (1, 'Imbentaryo'),
      (2, 'Kasaysayan ng Paggamit'),
      (3, 'Mga Abiso'),
      (4, 'Settings'),
    ]) {
      await tester.tap(find.byKey(ValueKey('nav-$tab')));
      await tester.pumpAndSettle();
      expect(find.text(title), findsWidgets, reason: title);
    }

    // Item details and the edit form.
    await tester.tap(find.byKey(const ValueKey('nav-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tubig'));
    await tester.pumpAndSettle();
    expect(find.text('Detalye ng Item'), findsOneWidget);
    await tester.tap(find.byTooltip('I-edit'));
    await tester.pumpAndSettle();
    expect(find.text('I-edit ang Supply'), findsOneWidget);
  });
}
