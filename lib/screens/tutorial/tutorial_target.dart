import 'package:flutter/widgets.dart';

/// Marks a widget the tutorial can highlight, by [id]. Has no effect on
/// layout or behaviour.
class TutorialTarget extends StatefulWidget {
  final String id;
  final Widget child;

  const TutorialTarget({super.key, required this.id, required this.child});

  @override
  State<TutorialTarget> createState() => _TutorialTargetState();
}

final Map<String, _TutorialTargetState> _targets = {};

class _TutorialTargetState extends State<TutorialTarget> {
  @override
  void initState() {
    super.initState();
    _targets[widget.id] = this;
  }

  @override
  void didUpdateWidget(TutorialTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id) {
      if (_targets[oldWidget.id] == this) _targets.remove(oldWidget.id);
      _targets[widget.id] = this;
    }
  }

  @override
  void dispose() {
    if (_targets[widget.id] == this) _targets.remove(widget.id);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The on-screen context of target [id], or null when it is not on the
/// current (top) screen.
BuildContext? tutorialTargetContext(String id) {
  final state = _targets[id];
  if (state == null || !state.mounted) return null;
  final route = ModalRoute.of(state.context);
  if (route != null && !route.isCurrent) return null;
  final box = state.context.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  return state.context;
}
