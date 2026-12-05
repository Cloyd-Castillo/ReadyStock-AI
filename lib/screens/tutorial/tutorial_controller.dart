// F12 first-run tutorial: steps, plan, and run state. No UI here; the
// overlay (tutorial_host.dart) draws the current step and moves around the
// app. Screens only call [TutorialController.report] when the user does
// something a step is waiting for.

import 'package:flutter/widgets.dart';

/// Where a step happens; the host navigates there before showing it.
enum TutorialPlace {
  dashboard,
  inventory,
  sampleItem,
  history,
  notifications,
  readiness,
  settings,
}

enum TutorialStepKind {
  /// Pick English or Filipino.
  language,

  /// Household size and target days.
  household,

  /// Explain something; the user taps Next.
  info,

  /// The user must do something (tap, fill a form); [TutorialStep.waitFor]
  /// names the event that completes it.
  action,

  /// Keep or delete sample items, then done.
  finish,
}

enum TutorialMode {
  /// First launch: every step, cannot be skipped.
  firstRun,

  /// After an update: only steps newer than the saved version, cannot be
  /// skipped.
  whatsNew,

  /// Started from Help & Guide: can be skipped.
  replay,
}

class TutorialStep {
  /// Also the text key: `tutorial.<id>.title` / `.body` (and `.doing` for
  /// action steps, shown while the user is doing it).
  final String id;

  /// App version that added this step (Phase 1 = 1).
  final int version;

  /// Steps with the same section can be replayed on their own.
  final String section;
  final TutorialStepKind kind;
  final TutorialPlace? place;

  /// [TutorialTarget] id to highlight, or `sample` for the sample item row.
  final String? target;

  /// Event that completes an action step.
  final String? waitFor;

  const TutorialStep({
    required this.id,
    required this.section,
    required this.kind,
    this.version = 1,
    this.place,
    this.target,
    this.waitFor,
  });
}

/// Events screens report.
abstract final class TutorialEvent {
  static const supplyAdded = 'supply_added';
  static const itemOpened = 'item_opened';
  static const stockDeducted = 'stock_deducted';
}

/// Target id that means "the row of the sample item just added".
const String sampleTarget = 'sample';

/// The tutorial. Phase 1 steps are version 1; Phase 2 (F7 typhoon alerts)
/// added version 2; Phase 3 (F8/F9 family sync) added version 3.
const List<TutorialStep> tutorialSteps = [
  TutorialStep(
    id: 'language',
    section: 'start',
    kind: TutorialStepKind.language,
  ),
  TutorialStep(
    id: 'household',
    section: 'start',
    kind: TutorialStepKind.household,
  ),
  TutorialStep(
    id: 'dashboard',
    section: 'dashboard',
    kind: TutorialStepKind.info,
    place: TutorialPlace.dashboard,
    target: 'dashboard-overview',
  ),
  TutorialStep(
    id: 'add',
    section: 'supplies',
    kind: TutorialStepKind.action,
    place: TutorialPlace.inventory,
    target: 'inventory-add',
    waitFor: TutorialEvent.supplyAdded,
  ),
  TutorialStep(
    id: 'open',
    section: 'supplies',
    kind: TutorialStepKind.action,
    place: TutorialPlace.inventory,
    target: sampleTarget,
    waitFor: TutorialEvent.itemOpened,
  ),
  TutorialStep(
    id: 'deduct',
    section: 'supplies',
    kind: TutorialStepKind.action,
    place: TutorialPlace.sampleItem,
    target: 'details-deduct',
    waitFor: TutorialEvent.stockDeducted,
  ),
  TutorialStep(
    id: 'daysLeft',
    section: 'supplies',
    kind: TutorialStepKind.info,
    place: TutorialPlace.sampleItem,
    target: 'details-forecast',
  ),
  TutorialStep(
    id: 'history',
    section: 'tabs',
    kind: TutorialStepKind.info,
    place: TutorialPlace.history,
  ),
  TutorialStep(
    id: 'notifications',
    section: 'tabs',
    kind: TutorialStepKind.info,
    place: TutorialPlace.notifications,
  ),
  TutorialStep(
    id: 'readiness',
    section: 'readiness',
    kind: TutorialStepKind.info,
    place: TutorialPlace.readiness,
  ),
  TutorialStep(
    id: 'region',
    section: 'typhoon',
    kind: TutorialStepKind.info,
    version: 2,
    place: TutorialPlace.settings,
    target: 'setting-region',
  ),
  TutorialStep(
    id: 'family',
    section: 'family',
    kind: TutorialStepKind.info,
    version: 3,
    place: TutorialPlace.settings,
    target: 'setting-family',
  ),
  TutorialStep(
    id: 'help',
    section: 'help',
    kind: TutorialStepKind.info,
    place: TutorialPlace.settings,
    target: 'setting-help',
  ),
  TutorialStep(id: 'finish', section: 'finish', kind: TutorialStepKind.finish),
];

/// Sections that can be replayed on their own, in order.
const List<String> replaySections = [
  'dashboard',
  'supplies',
  'tabs',
  'readiness',
  'typhoon',
  'family',
  'help',
];

/// Highest step version: what `tutorial_version_done` is set to at the end.
int currentTutorialVersion([List<TutorialStep> steps = tutorialSteps]) =>
    steps.fold(0, (v, s) => s.version > v ? s.version : v);

/// The steps one run shows. Every run ends with the finish step.
///
/// - first run: all steps
/// - what's new: steps newer than [doneVersion]
/// - replay: all steps, or only those in [sections]
List<TutorialStep> tutorialPlan(
  List<TutorialStep> steps, {
  required TutorialMode mode,
  int doneVersion = 0,
  Set<String>? sections,
}) {
  bool isFinish(TutorialStep s) => s.kind == TutorialStepKind.finish;
  final body = steps.where((s) => !isFinish(s)).where(switch (mode) {
    TutorialMode.firstRun => (s) => true,
    TutorialMode.whatsNew => (s) => s.version > doneVersion,
    TutorialMode.replay => (
      s,
    ) => sections == null || sections.contains(s.section),
  });
  return [...body, ...steps.where(isFinish)];
}

/// One tutorial run at a time, shared by the host and the screens.
class TutorialController extends ChangeNotifier {
  TutorialController({this.steps = tutorialSteps});

  final List<TutorialStep> steps;

  /// The app's navigator, so the tutorial can move between screens.
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  /// Set by the main screen: switches the bottom tab.
  void Function(int tab)? showTab;

  List<TutorialStep> _plan = const [];
  int _index = 0;
  TutorialMode _mode = TutorialMode.firstRun;
  bool _running = false;
  bool _doing = false;
  int? _sampleId;
  int _runId = 0;

  bool get running => _running;

  /// Changes every time a run starts.
  int get runId => _runId;
  TutorialMode get mode => _mode;
  TutorialStep? get current => _running ? _plan[_index] : null;
  int get stepNumber => _index + 1;
  int get stepCount => _plan.length;

  /// Replays can be skipped; the first run and "what's new" cannot.
  bool get skippable => _mode == TutorialMode.replay;

  /// The Android back button must not leave the app mid-tutorial.
  bool get blocksBack => _running && !skippable;

  /// True after the user tapped the highlighted control of an action step,
  /// while they fill a form or dialog.
  bool get doing => _doing;

  /// The item added during this run, used by later steps.
  int? get sampleId => _sampleId;

  void start(TutorialMode mode, {int doneVersion = 0, Set<String>? sections}) {
    _plan = tutorialPlan(
      steps,
      mode: mode,
      doneVersion: doneVersion,
      sections: sections,
    );
    _mode = mode;
    _runId++;
    _index = 0;
    _doing = false;
    _running = true;
    notifyListeners();
  }

  void next() {
    if (!_running) return;
    if (_index < _plan.length - 1) _index++;
    _doing = false;
    notifyListeners();
  }

  /// Replays only: jump to the finish step.
  void skip() {
    if (!skippable) return;
    _index = _plan.length - 1;
    _doing = false;
    notifyListeners();
  }

  void targetTapped() {
    if (current?.kind != TutorialStepKind.action || _doing) return;
    _doing = true;
    notifyListeners();
  }

  /// Back to the highlighted control (e.g. the user wandered off).
  void showAgain() {
    _doing = false;
    notifyListeners();
  }

  /// Screens call this when the user does something. Completes the current
  /// action step if it was waiting for [event]. Safe to call from build or
  /// initState: the change is applied after the frame.
  void report(String event, [int? supplyId]) {
    if (!_running) return;
    if (event == TutorialEvent.supplyAdded && supplyId != null) {
      _sampleId = supplyId;
    }
    if (current?.waitFor != event) return;
    final step = _index;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_running && _index == step) next();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// Ends the run (after the finish step has saved what it needs).
  void complete() {
    _running = false;
    _doing = false;
    _sampleId = null;
    notifyListeners();
  }

  /// For tests.
  void reset() {
    complete();
    showTab = null;
  }
}

/// The app's tutorial.
final TutorialController tutorial = TutorialController();
