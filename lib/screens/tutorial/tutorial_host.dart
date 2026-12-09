import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/api_service.dart';
import '../../models/models.dart';
import '../../utils/insight_text.dart';
import '../../utils/strings.dart';
import '../../utils/ui_helpers.dart';
import '../item_details_screen.dart';
import '../readiness_screen.dart';
import 'tutorial_controller.dart';
import 'tutorial_target.dart';

/// Sits above the app's navigator (MaterialApp.builder). Starts the tutorial
/// when it has not been completed, and draws the current step over the real
/// screens: a dimmed screen with a spotlight on one control, plus a card.
class TutorialHost extends StatefulWidget {
  final Widget child;

  const TutorialHost({super.key, required this.child});

  @override
  State<TutorialHost> createState() => _TutorialHostState();
}

class _TutorialHostState extends State<TutorialHost> {
  static const _householdRange = (min: 1, max: 50);
  static const _daysRange = (min: 1, max: 30);

  /// Spotlight area, in this widget's coordinates; null = no spotlight.
  Rect? _hole;
  bool _scrolledToTarget = false;
  String? _enteredId;
  Timer? _timer;

  bool _busy = false;
  int _household = 4;
  int _targetDays = 3;
  List<Supply> _samples = [];

  @override
  void initState() {
    super.initState();
    tutorial.addListener(_changed);
    _startIfNeeded();
  }

  @override
  void dispose() {
    tutorial.removeListener(_changed);
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _startIfNeeded() async {
    final AppSettings settings;
    try {
      settings = await ApiService.instance.getSettings();
    } on ApiException {
      return; // The screens show the error.
    }
    final done = settings.tutorialVersionDone;
    if (!mounted || tutorial.running) return;
    if (done >= currentTutorialVersion(tutorial.steps)) return;
    tutorial.start(
      done == 0 ? TutorialMode.firstRun : TutorialMode.whatsNew,
      doneVersion: done,
    );
  }

  String? get _currentId =>
      tutorial.running ? '${tutorial.runId}:${tutorial.stepNumber}' : null;

  void _changed() {
    if (!mounted) return;
    final id = _currentId;
    if (id != _enteredId) {
      _enteredId = id;
      _hole = null;
      _scrolledToTarget = false;
      _busy = false;
      if (id != null) {
        final step = tutorial.current!;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_currentId == id) _enter(step);
        });
      }
    }
    if (tutorial.running) {
      _timer ??= Timer.periodic(
        const Duration(milliseconds: 300),
        (_) => _measure(),
      );
    } else {
      _timer?.cancel();
      _timer = null;
    }
    setState(() {});
  }

  Future<void> _enter(TutorialStep step) async {
    switch (step.kind) {
      case TutorialStepKind.household:
        await _loadHousehold();
      case TutorialStepKind.finish:
        await _loadSamples();
      default:
        break;
    }
    // Go to the step's screen unless its control is already showing.
    _measure();
    if (step.place != null && (step.target == null || _hole == null)) {
      await _goTo(step.place!);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  Future<void> _loadHousehold() async {
    try {
      final s = await ApiService.instance.getSettings();
      if (!mounted) return;
      setState(() {
        _household = s.householdSize;
        _targetDays = s.targetDays;
      });
    } on ApiException {
      // Keep the defaults.
    }
  }

  Future<void> _loadSamples() async {
    try {
      final all = await ApiService.instance.listSupplies();
      if (!mounted) return;
      setState(() => _samples = all.where((s) => s.sample).toList());
    } on ApiException {
      if (mounted) setState(() => _samples = []);
    }
  }

  // ---- moving around the app -------------------------------------------

  Future<void> _goTo(TutorialPlace place) async {
    final nav = tutorial.navigatorKey.currentState;
    if (nav == null) return;
    nav.popUntil((route) => route.isFirst);
    switch (place) {
      case TutorialPlace.dashboard:
        tutorial.showTab?.call(0);
      case TutorialPlace.inventory:
        tutorial.showTab?.call(1);
      case TutorialPlace.history:
        tutorial.showTab?.call(2);
      case TutorialPlace.notifications:
        tutorial.showTab?.call(3);
      case TutorialPlace.settings:
        tutorial.showTab?.call(4);
      case TutorialPlace.readiness:
        tutorial.showTab?.call(0);
        unawaited(
          nav.push(MaterialPageRoute(builder: (_) => const ReadinessScreen())),
        );
      case TutorialPlace.sampleItem:
        tutorial.showTab?.call(1);
        final supply = await _sampleSupply();
        if (supply == null) return;
        unawaited(
          nav.push(
            MaterialPageRoute(
              builder: (_) => ItemDetailsScreen(supply: supply),
            ),
          ),
        );
    }
  }

  /// The item added in this run, else the first item, else null.
  Future<Supply?> _sampleSupply() async {
    try {
      final id = tutorial.sampleId;
      if (id != null) return await ApiService.instance.getSupply(id);
      final all = await ApiService.instance.listSupplies();
      return all.isEmpty ? null : all.first;
    } on ApiException {
      return null;
    }
  }

  // ---- spotlight ----------------------------------------------------------

  String? _targetId(TutorialStep step) {
    if (step.target != sampleTarget) return step.target;
    final id = tutorial.sampleId;
    return id == null ? null : 'supply-$id';
  }

  void _measure() {
    if (!mounted) return;
    final step = tutorial.current;
    final id = step == null ? null : _targetId(step);
    final target = id == null ? null : tutorialTargetContext(id);
    final host = context.findRenderObject();
    Rect? rect;
    if (target != null && host is RenderBox && host.hasSize) {
      if (!_scrolledToTarget && Scrollable.maybeOf(target) != null) {
        _scrolledToTarget = true;
        Scrollable.ensureVisible(target, alignment: 0.4);
        WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
      }
      final box = target.findRenderObject()! as RenderBox;
      final topLeft = box.localToGlobal(Offset.zero, ancestor: host);
      rect = (topLeft & box.size).inflate(6);
    }
    if (rect != _hole) setState(() => _hole = rect);
  }

  // ---- actions ------------------------------------------------------------

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)
            ?.showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _chooseLanguage(String language) => _run(() async {
    await ApiService.instance.updateSettings({'language': language});
    setAppLanguage(language);
    tutorial.next();
  });

  Future<void> _saveHousehold() => _run(() async {
    await ApiService.instance.updateSettings({
      'household_size': _household,
      'target_days': _targetDays,
    });
    tutorial.next();
  });

  Future<void> _finish({required bool keepSamples}) => _run(() async {
    for (final s in _samples) {
      if (keepSamples) {
        await ApiService.instance.updateSupply(s.id, {'sample': false});
      } else {
        await ApiService.instance.deleteSupply(s.id);
      }
    }
    if (tutorial.mode != TutorialMode.replay) {
      await ApiService.instance.updateSettings({
        'tutorial_version_done': currentTutorialVersion(tutorial.steps),
      });
    }
    await _goTo(TutorialPlace.dashboard);
    tutorial.complete();
  });

  // ---- drawing ------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final step = tutorial.current;
    return Stack(
      children: [
        widget.child,
        if (step != null) Positioned.fill(child: _buildOverlay(step)),
      ],
    );
  }

  Widget _buildOverlay(TutorialStep step) {
    if (step.kind == TutorialStepKind.action && tutorial.doing) {
      return _buildBanner(step);
    }
    final hole = step.target == null ? null : _hole;
    final interactive = step.kind == TutorialStepKind.action && hole != null;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        return Stack(
          children: [
            IgnorePointer(
              child: CustomPaint(size: size, painter: _ScrimPainter(hole)),
            ),
            // Block taps everywhere except, on action steps, the spotlight.
            if (interactive)
              ..._blockAround(hole, size)
            else
              const Positioned.fill(child: _TapBlocker()),
            if (interactive)
              Positioned.fromRect(
                rect: hole,
                child: Listener(
                  key: const ValueKey('tutorial-hole'),
                  behavior: HitTestBehavior.translucent,
                  onPointerUp: (_) => tutorial.targetTapped(),
                ),
              ),
            _placeCard(_buildCard(step, hole), hole, size),
          ],
        );
      },
    );
  }

  List<Widget> _blockAround(Rect hole, Size size) => [
    Positioned(
      left: 0,
      top: 0,
      right: 0,
      height: hole.top,
      child: const _TapBlocker(),
    ),
    Positioned(
      left: 0,
      top: hole.bottom,
      right: 0,
      bottom: 0,
      child: const _TapBlocker(),
    ),
    Positioned(
      left: 0,
      top: hole.top,
      width: hole.left,
      height: hole.height,
      child: const _TapBlocker(),
    ),
    Positioned(
      left: hole.right,
      top: hole.top,
      right: 0,
      height: hole.height,
      child: const _TapBlocker(),
    ),
  ];

  /// Card above the spotlight when it is low on the screen, else below.
  Widget _placeCard(Widget card, Rect? hole, Size size) {
    final padded = SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: card,
          ),
        ),
      ),
    );
    if (hole == null) return Positioned.fill(child: Center(child: padded));
    final low = hole.center.dy > size.height / 2;
    return low
        ? Positioned(left: 0, right: 0, top: 0, child: padded)
        : Positioned(left: 0, right: 0, bottom: 0, child: padded);
  }

  Widget _buildCard(TutorialStep step, Rect? hole) {
    final missingTarget = step.kind == TutorialStepKind.action && hole == null;
    return Material(
      key: const ValueKey('tutorial-card'),
      color: Colors.white,
      elevation: 8,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('tutorial.progress', {
                'step': tutorial.stepNumber,
                'total': tutorial.stepCount,
              }),
              style: const TextStyle(fontSize: 12, color: Colors.black45),
            ),
            const SizedBox(height: 4),
            Text(
              tr('tutorial.${step.id}.title'),
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
                color: kNavy,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              tr('tutorial.${step.id}.body'),
              style: const TextStyle(fontSize: 14, color: Colors.black87),
            ),
            const SizedBox(height: 8),
            ..._stepControls(step, missingTarget),
          ],
        ),
      ),
    );
  }

  List<Widget> _stepControls(TutorialStep step, bool missingTarget) {
    final skip = tutorial.skippable && step.kind != TutorialStepKind.finish
        ? TextButton(
            key: const ValueKey('tutorial-skip'),
            onPressed: _busy ? null : tutorial.skip,
            child: Text(tr('tutorial.skip')),
          )
        : null;
    Widget row(List<Widget> buttons) => Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [?skip, const Spacer(), ...buttons],
    );
    switch (step.kind) {
      case TutorialStepKind.language:
        return [
          for (final (language, key) in [
            (english, 'tutorial-lang-en'),
            (filipino, 'tutorial-lang-fil'),
          ])
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  key: ValueKey(key),
                  onPressed: _busy ? null : () => _chooseLanguage(language),
                  child: Text(language),
                ),
              ),
            ),
          if (skip != null) row(const []),
        ];
      case TutorialStepKind.household:
        return [
          _stepper(
            label: tr('settings.household'),
            value: peopleText(_household),
            keyPrefix: 'tutorial-household',
            onMinus: _household > _householdRange.min
                ? () => setState(() => _household--)
                : null,
            onPlus: _household < _householdRange.max
                ? () => setState(() => _household++)
                : null,
          ),
          _stepper(
            label: tr('settings.targetDays'),
            value: dayCountText(_targetDays),
            keyPrefix: 'tutorial-days',
            onMinus: _targetDays > _daysRange.min
                ? () => setState(() => _targetDays--)
                : null,
            onPlus: _targetDays < _daysRange.max
                ? () => setState(() => _targetDays++)
                : null,
          ),
          row([_nextButton(_saveHousehold)]),
        ];
      case TutorialStepKind.info:
        return [
          row([_nextButton(tutorial.next)]),
        ];
      case TutorialStepKind.action:
        return [
          row([
            if (missingTarget)
              FilledButton(
                key: const ValueKey('tutorial-show-me'),
                onPressed: _busy || step.place == null
                    ? null
                    : () => _run(() => _goTo(step.place!)),
                style: FilledButton.styleFrom(backgroundColor: kNavy),
                child: Text(tr('tutorial.showMe')),
              ),
          ]),
        ];
      case TutorialStepKind.finish:
        if (_samples.isEmpty) {
          return [
            row([
              FilledButton(
                key: const ValueKey('tutorial-finish'),
                onPressed: _busy ? null : () => _finish(keepSamples: true),
                style: FilledButton.styleFrom(backgroundColor: kGreen),
                child: Text(tr('tutorial.done')),
              ),
            ]),
          ];
        }
        return [
          Text(
            tr('tutorial.finish.samples', {
              'names': _samples.map((s) => s.name).join(', '),
            }),
            style: const TextStyle(fontWeight: FontWeight.w600, color: kNavy),
          ),
          const SizedBox(height: 4),
          row([
            TextButton(
              key: const ValueKey('tutorial-delete'),
              onPressed: _busy ? null : () => _finish(keepSamples: false),
              child: Text(
                tr('tutorial.finish.delete'),
                style: const TextStyle(color: kRed),
              ),
            ),
            FilledButton(
              key: const ValueKey('tutorial-keep'),
              onPressed: _busy ? null : () => _finish(keepSamples: true),
              style: FilledButton.styleFrom(backgroundColor: kGreen),
              child: Text(tr('tutorial.finish.keep')),
            ),
          ]),
        ];
    }
  }

  Widget _nextButton(VoidCallback onPressed) => FilledButton(
    key: const ValueKey('tutorial-next'),
    onPressed: _busy ? null : onPressed,
    style: FilledButton.styleFrom(backgroundColor: kNavy),
    child: Text(tr('tutorial.next')),
  );

  Widget _stepper({
    required String label,
    required String value,
    required String keyPrefix,
    required VoidCallback? onMinus,
    required VoidCallback? onPlus,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w600, color: kNavy),
          ),
        ),
        IconButton(
          key: ValueKey('$keyPrefix-minus'),
          onPressed: onMinus,
          icon: const Icon(Icons.remove_circle_outline),
          color: kNavy,
        ),
        Text(
          value,
          key: ValueKey('$keyPrefix-value'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        IconButton(
          key: ValueKey('$keyPrefix-plus'),
          onPressed: onPlus,
          icon: const Icon(Icons.add_circle_outline),
          color: kNavy,
        ),
      ],
    );
  }

  /// While the user fills a form or dialog: a strip at the top saying what
  /// to do, everything else usable.
  Widget _buildBanner(TutorialStep step) {
    return Align(
      alignment: Alignment.topCenter,
      child: Material(
        key: const ValueKey('tutorial-banner'),
        color: kNavy,
        elevation: 6,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(
              children: [
                const Icon(Icons.school_outlined, color: Colors.white),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tr('tutorial.${step.id}.doing'),
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                  ),
                ),
                TextButton(
                  key: const ValueKey('tutorial-show-again'),
                  onPressed: tutorial.showAgain,
                  child: Text(
                    tr('tutorial.showMe'),
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Swallows taps.
class _TapBlocker extends StatelessWidget {
  const _TapBlocker();

  @override
  Widget build(BuildContext context) =>
      const AbsorbPointer(child: SizedBox.expand());
}

/// Dims the screen, leaving a rounded hole around the spotlight.
class _ScrimPainter extends CustomPainter {
  final Rect? hole;

  const _ScrimPainter(this.hole);

  @override
  void paint(Canvas canvas, Size size) {
    final screen = Path()..addRect(Offset.zero & size);
    final dim = Paint()..color = Colors.black.withValues(alpha: 0.6);
    if (hole == null) {
      canvas.drawPath(screen, dim);
      return;
    }
    final spot = RRect.fromRectAndRadius(hole!, const Radius.circular(14));
    canvas.drawPath(
      Path.combine(PathOperation.difference, screen, Path()..addRRect(spot)),
      dim,
    );
    canvas.drawRRect(
      spot,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_ScrimPainter old) => old.hole != hole;
}
