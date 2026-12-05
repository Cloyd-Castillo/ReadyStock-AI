// F11: disaster-mode ration planner using uniform-cost search (pure Dart).
//
// Question: "Relief is expected in H days. What daily ration plan keeps us
// supplied until then with the least hardship?"
//
// State      (d, Lw, Lf): day d, cumulative Water / Food ration given so far,
//            in quarter units (a full day's ration = 4 quarters).
// Initial    (0, 0, 0)
// Actions    a ration level per group per day: 100%, 75% or 50%
//            (4, 3 or 2 quarters). A group with no items stays at 100%.
// Transition (d + 1, Lw + lw, Lf + lf)
// Constraint every item keeps stock: q - n * u * L / 4 >= 0 for the item's
//            group. Infeasible moves are removed, not made expensive.
// Goal       d = H
// Step cost  3 * (1 - water level) + 2 * (1 - food level): water hardship
//            counts more. Kept in quarters (3 * missing + 2 * missing) so the
//            search uses whole numbers; the plan reports it divided by 4.

import '../models/models.dart';

/// Ration levels in quarters, full ration first.
const List<int> _levels = [4, 3, 2];
const int _full = 4;
const int _waterWeight = 3;
const int _foodWeight = 2;

/// Lets values computed in floating point count as "exactly enough".
const double _epsilon = 1e-9;

/// Plans daily water and food rations for [reliefDays] days.
RationPlan planRations(
  List<RationPlanItem> items, {
  required int householdSize,
  required int reliefDays,
}) {
  if (reliefDays < 1) throw ArgumentError('reliefDays must be at least 1');
  if (householdSize < 1) {
    throw ArgumentError('householdSize must be at least 1');
  }

  final water = items.where((i) => i.group == 'water').toList();
  final food = items.where((i) => i.group == 'food').toList();
  final waterCap = _capacity(water, householdSize);
  final foodCap = _capacity(food, householdSize);
  final waterLevels = water.isEmpty ? const [_full] : _levels;
  final foodLevels = food.isEmpty ? const [_full] : _levels;

  final search = _UniformCostSearch(
    goalDay: reliefDays,
    waterLevels: waterLevels,
    foodLevels: foodLevels,
    waterCap: waterCap,
    foodCap: foodCap,
  );
  final days = search.run();

  final minimum = _levels.last * reliefDays; // lowest ration every day
  final short = items
      .where((i) => _quarterCapacity(i, householdSize) + _epsilon < minimum)
      .toList();

  return RationPlan(
    reliefDays: reliefDays,
    householdSize: householdSize,
    items: items,
    feasible: days != null,
    days: days ?? const [],
    cost: search.bestCost / _full,
    expanded: search.expanded,
    shortItems: short,
  );
}

/// Most quarter-rations [item] can give the household: 4q / (n * u).
double _quarterCapacity(RationPlanItem item, int householdSize) =>
    _full * item.quantity / (householdSize * item.perPersonDaily);

/// The group's limit: its scarcest item. Unlimited for an empty group.
double _capacity(List<RationPlanItem> group, int householdSize) {
  var cap = double.infinity;
  for (final i in group) {
    final c = _quarterCapacity(i, householdSize);
    if (c < cap) cap = c;
  }
  return cap;
}

class _Node {
  final int cost;
  final int order; // insertion order, so ties pop first-in first-out
  final int day;
  final int water;
  final int food;

  const _Node(this.cost, this.order, this.day, this.water, this.food);

  bool before(_Node other) =>
      cost != other.cost ? cost < other.cost : order < other.order;
}

/// Minimal binary min-heap (priority queue) ordered by cost.
class _Frontier {
  final List<_Node> _heap = [];

  bool get isEmpty => _heap.isEmpty;

  void push(_Node node) {
    _heap.add(node);
    var i = _heap.length - 1;
    while (i > 0) {
      final parent = (i - 1) ~/ 2;
      if (!_heap[i].before(_heap[parent])) break;
      _swap(i, parent);
      i = parent;
    }
  }

  _Node pop() {
    final top = _heap.first;
    final last = _heap.removeLast();
    if (_heap.isNotEmpty) {
      _heap[0] = last;
      var i = 0;
      while (true) {
        final left = 2 * i + 1;
        final right = left + 1;
        var smallest = i;
        if (left < _heap.length && _heap[left].before(_heap[smallest])) {
          smallest = left;
        }
        if (right < _heap.length && _heap[right].before(_heap[smallest])) {
          smallest = right;
        }
        if (smallest == i) break;
        _swap(i, smallest);
        i = smallest;
      }
    }
    return top;
  }

  void _swap(int a, int b) {
    final t = _heap[a];
    _heap[a] = _heap[b];
    _heap[b] = t;
  }
}

class _UniformCostSearch {
  final int goalDay;
  final List<int> waterLevels;
  final List<int> foodLevels;
  final double waterCap;
  final double foodCap;

  /// Best known cost per state (the repeated-state check).
  final Map<int, int> _best = {};

  /// How each state was best reached: (previous state, water, food levels).
  final Map<int, (int, int, int)> _parent = {};

  int expanded = 0;
  int bestCost = 0;

  _UniformCostSearch({
    required this.goalDay,
    required this.waterLevels,
    required this.foodLevels,
    required this.waterCap,
    required this.foodCap,
  });

  /// Largest cumulative level, plus one, so (d, Lw, Lf) packs into one int.
  int get _span => _full * goalDay + 1;

  int _key(int day, int water, int food) =>
      (day * _span + water) * _span + food;

  /// The cheapest day-by-day plan, or null when no plan reaches the goal.
  List<RationDay>? run() {
    final frontier = _Frontier();
    var order = 0;
    final start = _key(0, 0, 0);
    _best[start] = 0;
    frontier.push(_Node(0, order++, 0, 0, 0));

    while (!frontier.isEmpty) {
      final node = frontier.pop();
      final key = _key(node.day, node.water, node.food);
      if (node.cost > _best[key]!) continue; // stale entry

      if (node.day == goalDay) {
        bestCost = node.cost;
        return _planTo(key);
      }
      expanded++;

      for (final w in waterLevels) {
        final water = node.water + w;
        if (water > waterCap + _epsilon) continue;
        for (final f in foodLevels) {
          final food = node.food + f;
          if (food > foodCap + _epsilon) continue;
          final cost =
              node.cost +
              _waterWeight * (_full - w) +
              _foodWeight * (_full - f);
          final next = _key(node.day + 1, water, food);
          final known = _best[next];
          if (known != null && cost >= known) continue;
          _best[next] = cost;
          _parent[next] = (key, w, f);
          frontier.push(_Node(cost, order++, node.day + 1, water, food));
        }
      }
    }
    return null;
  }

  List<RationDay> _planTo(int goal) {
    final levels = <(int, int)>[];
    var key = goal;
    while (_parent.containsKey(key)) {
      final (previous, w, f) = _parent[key]!;
      levels.add((w, f));
      key = previous;
    }
    final ordered = levels.reversed.toList();
    return [
      for (var d = 0; d < ordered.length; d++)
        RationDay(
          day: d + 1,
          waterPercent: ordered[d].$1 * 25,
          foodPercent: ordered[d].$2 * 25,
        ),
    ];
  }
}
