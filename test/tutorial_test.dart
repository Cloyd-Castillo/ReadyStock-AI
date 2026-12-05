import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_stock/api/api_service.dart';
import 'package:ready_stock/main.dart';
import 'package:ready_stock/screens/tutorial/tutorial_controller.dart';
import 'package:ready_stock/utils/strings.dart';

import 'support/storage.dart';

const _step = TutorialStep(id: 'a', section: 's', kind: TutorialStepKind.info);
const _finish = TutorialStep(
  id: 'end',
  section: 'end',
  kind: TutorialStepKind.finish,
);

Finder _key(String key) => find.byKey(ValueKey(key));

/// A phone-sized screen.
void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1233, 2673); // 411 x 891
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Future<LocalStore> _launch(WidgetTester tester, {bool done = false}) async {
  _phone(tester);
  final store = LocalStore(done ? tutorialDoneStorage() : MemoryStorage());
  ApiService.instance = store;
  await tester.pumpWidget(const ReadyStockApp());
  await tester.pumpAndSettle();
  return store;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// The tutorial card showing step [stepId].
Finder _card(String stepId) => find.descendant(
  of: _key('tutorial-card'),
  matching: find.text(tr('tutorial.$stepId.title')),
);

/// The "supplies" section: add [name], open it, deduct one, days left.
Future<void> _doSupplies(WidgetTester tester, String name) async {
  expect(_card('add'), findsOneWidget);
  await _tap(tester, find.byType(FloatingActionButton));
  expect(_key('tutorial-banner'), findsOneWidget);
  await tester.enterText(
    find.widgetWithText(TextFormField, 'e.g. Water'),
    name,
  );
  FocusManager.instance.primaryFocus?.unfocus(); // else the field scrolls back
  await tester.pump();
  await tester.ensureVisible(find.text('Save Item'));
  await tester.pumpAndSettle();
  await _tap(tester, find.text('Save Item'));

  expect(_card('open'), findsOneWidget);
  await _tap(tester, find.text(name));

  expect(_card('deduct'), findsOneWidget);
  await tester.ensureVisible(find.text('Deduct Stock'));
  await tester.pumpAndSettle();
  await _tap(tester, find.text('Deduct Stock'));
  await tester.enterText(find.byType(TextField), '1');
  await _tap(tester, find.text('OK'));

  expect(_card('daysLeft'), findsOneWidget);
  await _tap(tester, _key('tutorial-next'));
}

void main() {
  tearDown(() {
    tutorial.reset();
    setAppLanguage(english);
  });

  group('tutorial plan', () {
    const steps = [
      TutorialStep(id: 'old', section: 'one', kind: TutorialStepKind.info),
      TutorialStep(
        id: 'new',
        section: 'two',
        kind: TutorialStepKind.info,
        version: 2,
      ),
      _finish,
    ];

    List<String> ids(List<TutorialStep> plan) => plan.map((s) => s.id).toList();

    test('first run shows every step', () {
      expect(ids(tutorialPlan(steps, mode: TutorialMode.firstRun)), [
        'old',
        'new',
        'end',
      ]);
    });

    test("what's new shows only steps added since the saved version", () {
      final plan = tutorialPlan(
        steps,
        mode: TutorialMode.whatsNew,
        doneVersion: 1,
      );
      expect(ids(plan), ['new', 'end']);
      expect(currentTutorialVersion(steps), 2);
    });

    test('replay can pick sections and always ends with finish', () {
      final plan = tutorialPlan(
        steps,
        mode: TutorialMode.replay,
        sections: {'one'},
      );
      expect(ids(plan), ['old', 'end']);
    });

    test('the tutorial starts with language and ends with finish', () {
      expect(tutorialSteps.first.kind, TutorialStepKind.language);
      expect(tutorialSteps.last.kind, TutorialStepKind.finish);
      // Phase 2 (F7) added the region step; Phase 3 (F9) the family step.
      expect(currentTutorialVersion(), 3);
      final region = tutorialSteps.singleWhere((s) => s.id == 'region');
      expect(region.version, 2);
      final family = tutorialSteps.singleWhere((s) => s.id == 'family');
      expect(family.version, 3);
      final sections = tutorialSteps.map((s) => s.section).toSet();
      expect(sections, containsAll(replaySections));
    });
  });

  group('tutorial controller', () {
    test('only replays can be skipped or left with back', () {
      final c = TutorialController(steps: const [_step, _step, _finish]);
      c.start(TutorialMode.firstRun);
      expect(c.skippable, isFalse);
      expect(c.blocksBack, isTrue);
      c.skip();
      expect(c.stepNumber, 1);

      c.start(TutorialMode.replay);
      expect(c.blocksBack, isFalse);
      c.skip();
      expect(c.current, _finish);
      c.complete();
      expect(c.running, isFalse);
      expect(c.blocksBack, isFalse);
    });

    test('next stops at the last step', () {
      final c = TutorialController(steps: const [_step, _finish]);
      c.start(TutorialMode.firstRun);
      c.next();
      c.next();
      expect(c.current, _finish);
    });
  });

  testWidgets('first launch runs the whole tutorial once', (tester) async {
    final store = await _launch(tester);

    expect(_key('tutorial-card'), findsOneWidget);
    expect(_card('language'), findsOneWidget);
    expect(_key('tutorial-skip'), findsNothing);

    // The back button does not leave the tutorial.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_card('language'), findsOneWidget);

    await _tap(tester, _key('tutorial-lang-en'));
    expect(_card('household'), findsOneWidget);
    await _tap(tester, _key('tutorial-household-plus'));
    await _tap(tester, _key('tutorial-days-plus'));
    await _tap(tester, _key('tutorial-next'));
    final settings = await store.getSettings();
    expect(settings.householdSize, 5);
    expect(settings.targetDays, 4);

    expect(_card('dashboard'), findsOneWidget);
    await _tap(tester, _key('tutorial-next'));

    await _doSupplies(tester, 'Rice');
    expect((await store.listSupplies()).single.sample, isTrue);

    for (final id in [
      'history',
      'notifications',
      'readiness',
      'region',
      'family',
      'help',
    ]) {
      expect(_card(id), findsOneWidget, reason: id);
      await _tap(tester, _key('tutorial-next'));
    }

    expect(_card('finish'), findsOneWidget);
    expect(find.textContaining('Rice'), findsWidgets);
    await _tap(tester, _key('tutorial-keep'));

    expect(_key('tutorial-card'), findsNothing);
    expect(tutorial.running, isFalse);
    final rice = (await store.listSupplies()).single;
    expect(rice.sample, isFalse);
    expect(rice.quantity, 1);
    expect(
      (await store.getSettings()).tutorialVersionDone,
      currentTutorialVersion(),
    );
    expect(find.text('Recent Activity'), findsOneWidget);
  });

  testWidgets('a finished tutorial does not start again', (tester) async {
    await _launch(tester, done: true);
    expect(_key('tutorial-card'), findsNothing);
    expect(tutorial.running, isFalse);
  });

  testWidgets("after an update, only the new steps are shown", (tester) async {
    _phone(tester);
    // A user who finished the Phase 1 tutorial (version 1).
    final store = LocalStore(
      MemoryStorage()..value = '{"settings": {"tutorial_version_done": 1}}',
    );
    ApiService.instance = store;
    await tester.pumpWidget(const ReadyStockApp());
    await tester.pumpAndSettle();

    expect(_card('region'), findsOneWidget);
    expect(_key('tutorial-skip'), findsNothing);
    expect(_key('setting-region'), findsOneWidget);
    await _tap(tester, _key('tutorial-next'));

    expect(_card('family'), findsOneWidget);
    expect(_key('setting-family'), findsOneWidget);
    await _tap(tester, _key('tutorial-next'));

    expect(_card('finish'), findsOneWidget);
    await _tap(tester, _key('tutorial-finish'));
    expect(tutorial.running, isFalse);
    expect((await store.getSettings()).tutorialVersionDone, 3);
  });

  testWidgets("after the Phase 2 update, only the family step is shown", (
    tester,
  ) async {
    _phone(tester);
    final store = LocalStore(
      MemoryStorage()..value = '{"settings": {"tutorial_version_done": 2}}',
    );
    ApiService.instance = store;
    await tester.pumpWidget(const ReadyStockApp());
    await tester.pumpAndSettle();

    expect(_card('family'), findsOneWidget);
    expect(_card('region'), findsNothing);
    await _tap(tester, _key('tutorial-next'));

    expect(_card('finish'), findsOneWidget);
    await _tap(tester, _key('tutorial-finish'));
    expect((await store.getSettings()).tutorialVersionDone, 3);
  });

  testWidgets('choosing Filipino switches the tutorial too', (tester) async {
    final store = await _launch(tester);
    await _tap(tester, _key('tutorial-lang-fil'));

    expect(appLanguage.value, filipino);
    expect((await store.getSettings()).language, filipino);
    expect(_card('household'), findsOneWidget);
    expect(find.text('Bilang ng Tao sa Bahay'), findsOneWidget);
  });

  testWidgets('a replay from Help can be skipped and changes nothing', (
    tester,
  ) async {
    final store = await _launch(tester, done: true);
    await _tap(tester, _key('nav-4'));
    await tester.scrollUntilVisible(_key('setting-help'), 200);
    await tester.pumpAndSettle();
    await _tap(tester, _key('setting-help'));
    await _tap(tester, _key('help-replay-tabs'));

    expect(_card('history'), findsOneWidget);
    expect(tr('tutorial.progress', {'step': 1, 'total': 3}), isNotEmpty);
    await _tap(tester, _key('tutorial-skip'));
    expect(_card('finish'), findsOneWidget);
    await _tap(tester, _key('tutorial-finish'));

    expect(tutorial.running, isFalse);
    expect(
      (await store.getSettings()).tutorialVersionDone,
      currentTutorialVersion(),
    );
    expect(await store.listSupplies(), isEmpty);
  });

  testWidgets('the sample item can be deleted at the end', (tester) async {
    final store = await _launch(tester, done: true);
    await store.createSupply({'name': 'Flashlight', 'quantity': 1});
    tutorial.start(TutorialMode.replay, sections: {'supplies'});
    await tester.pumpAndSettle();

    await _doSupplies(tester, 'Candles');

    expect(_card('finish'), findsOneWidget);
    await _tap(tester, _key('tutorial-delete'));

    final names = (await store.listSupplies()).map((s) => s.name);
    expect(names, ['Flashlight']);
    expect(tutorial.running, isFalse);
  });

  group('Help & Guide', () {
    testWidgets('search finds guides and problems', (tester) async {
      await _launch(tester, done: true);
      await _tap(tester, _key('dashboard-help'));
      await _tap(tester, _key('help-sheet-guide'));
      expect(find.text(tr('help.title')), findsOneWidget);

      await tester.enterText(_key('help-search'), 'back up');
      await tester.pumpAndSettle();
      expect(find.text(tr('faq.backup.q')), findsOneWidget);
      expect(find.text(tr('faq.backup.a')), findsOneWidget);
      expect(find.text(tr('guide.dashboard.title')), findsNothing);

      await tester.enterText(_key('help-search'), 'zzzz');
      await tester.pumpAndSettle();
      expect(find.text(tr('help.noResults')), findsOneWidget);
    });

    testWidgets('common problems can be opened first', (tester) async {
      await _launch(tester, done: true);
      await _tap(tester, _key('dashboard-help'));
      await _tap(tester, _key('help-sheet-problems'));
      tester.view.physicalSize = const Size(1233, 9000); // build every tile
      await tester.pumpAndSettle();

      final problems = tester.getTopLeft(find.text(tr('help.problems')));
      final guides = tester.getTopLeft(find.text(tr('help.guides')));
      expect(problems.dy, lessThan(guides.dy));

      await _tap(tester, find.text(tr('faq.sample.q')));
      expect(find.text(tr('faq.sample.a')), findsOneWidget);
    });

    testWidgets('the sheet can replay the whole tutorial', (tester) async {
      await _launch(tester, done: true);
      await _tap(tester, _key('dashboard-help'));
      await _tap(tester, _key('help-sheet-replay'));

      expect(tutorial.mode, TutorialMode.replay);
      expect(_card('language'), findsOneWidget);
      expect(_key('tutorial-skip'), findsOneWidget);
    });
  });
}
