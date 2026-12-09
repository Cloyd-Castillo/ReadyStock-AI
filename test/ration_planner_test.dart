import 'package:flutter_test/flutter_test.dart';
import 'package:ready_stock/data/ration_planner.dart';
import 'package:ready_stock/data/store.dart';
import 'package:ready_stock/models/models.dart';

RationPlanItem _item(
  String name,
  String group, {
  required int quantity,
  double perPersonDaily = 1,
  int id = 0,
}) => RationPlanItem(
  supplyId: id,
  name: name,
  unit: 'Bottles',
  group: group,
  quantity: quantity,
  perPersonDaily: perPersonDaily,
);

/// Quarter-rations a group can give in total: its scarcest item.
double _cap(List<RationPlanItem> group, int n) => group.isEmpty
    ? double.infinity
    : group
          .map((i) => 4 * i.quantity / (n * i.perPersonDaily))
          .reduce((a, b) => a < b ? a : b);

/// Closed-form optimum, used to check the search: each group gets as many
/// quarters as it can (at most 4H, at least 2H). Null when infeasible.
double? _optimalCost(List<RationPlanItem> items, int n, int h) {
  double? groupCut(String group) {
    final cap = _cap(items.where((i) => i.group == group).toList(), n);
    final total = cap.isInfinite ? 4 * h : (cap + 1e-9).floor();
    final given = total > 4 * h ? 4 * h : total;
    return given < 2 * h ? null : (4 * h - given).toDouble();
  }

  final water = groupCut('water');
  final food = groupCut('food');
  if (water == null || food == null) return null;
  return (3 * water + 2 * food) / 4;
}

/// Checks the plan's days are valid and never run an item out.
void _expectValidPlan(RationPlan plan, List<RationPlanItem> items, int n) {
  expect(plan.days.length, plan.reliefDays);
  var water = 0.0;
  var food = 0.0;
  for (final d in plan.days) {
    expect([50, 75, 100], contains(d.waterPercent));
    expect([50, 75, 100], contains(d.foodPercent));
    water += d.waterPercent / 100;
    food += d.foodPercent / 100;
    for (final i in items) {
      final used = n * i.perPersonDaily * (i.group == 'water' ? water : food);
      expect(i.quantity - used, greaterThanOrEqualTo(-1e-9));
    }
  }
}

void main() {
  group('planRations', () {
    test('full rations when there is enough', () {
      final items = [
        _item('Water', 'water', quantity: 20),
        _item('Rice', 'food', quantity: 20),
      ];
      final plan = planRations(items, householdSize: 2, reliefDays: 3);
      expect(plan.feasible, isTrue);
      expect(plan.cost, 0);
      expect(plan.days.length, 3);
      expect(plan.days.every((d) => d.waterPercent == 100), isTrue);
      expect(plan.days.every((d) => d.foodPercent == 100), isTrue);
      expect(plan.shortItems, isEmpty);
    });

    test('cuts water just enough to last', () {
      // 2 people x 1 a day x 3 days = 6 needed, only 5: 10 of 12 quarters.
      final items = [_item('Water', 'water', quantity: 5)];
      final plan = planRations(items, householdSize: 2, reliefDays: 3);
      expect(plan.feasible, isTrue);
      expect(plan.cost, 1.5); // 3 x 2 missing quarters / 4
      final given = plan.days.fold<int>(0, (s, d) => s + d.waterPercent);
      expect(given, 250);
      _expectValidPlan(plan, items, 2);
    });

    test('a group without items stays at 100%', () {
      final items = [_item('Water', 'water', quantity: 5)];
      final plan = planRations(items, householdSize: 2, reliefDays: 3);
      expect(plan.days.every((d) => d.foodPercent == 100), isTrue);
      expect(plan.hasWater, isTrue);
      expect(plan.hasFood, isFalse);
    });

    test('the scarcest item in a group sets the limit', () {
      final items = [
        _item('Rice', 'food', quantity: 50),
        _item('Canned Fish', 'food', quantity: 3),
      ];
      final plan = planRations(items, householdSize: 1, reliefDays: 4);
      // Canned Fish: 3 units = 12 quarters of 16.
      expect(plan.cost, 2 * 4 / 4);
      _expectValidPlan(plan, items, 1);
    });

    test('no plan when even half rations run out', () {
      final items = [
        _item('Water', 'water', quantity: 2, id: 1),
        _item('Rice', 'food', quantity: 20, id: 2),
      ];
      final plan = planRations(items, householdSize: 2, reliefDays: 3);
      expect(plan.feasible, isFalse);
      expect(plan.days, isEmpty);
      expect(plan.shortItems.map((i) => i.supplyId), [1]);
    });

    test('exactly half rations is still a plan', () {
      final items = [_item('Water', 'water', quantity: 3)];
      final plan = planRations(items, householdSize: 2, reliefDays: 3);
      expect(plan.feasible, isTrue);
      expect(plan.days.every((d) => d.waterPercent == 50), isTrue);
      expect(plan.shortItems, isEmpty);
    });

    test('works with fractional daily needs', () {
      final items = [_item('Rice', 'food', quantity: 2, perPersonDaily: 0.25)];
      // 4 people x 0.25 x 3 days = 3 needed, 2 on hand: 8 of 12 quarters.
      final plan = planRations(items, householdSize: 4, reliefDays: 3);
      expect(plan.feasible, isTrue);
      expect(plan.cost, 2 * 4 / 4);
      _expectValidPlan(plan, items, 4);
    });

    test('matches the best possible cost on many cases', () {
      for (final n in [1, 2, 3]) {
        for (var h = 1; h <= 6; h++) {
          for (var w = 0; w <= 3 * h; w++) {
            for (var f = 0; f <= 3 * h; f += 2) {
              final items = [
                _item('Water', 'water', quantity: w),
                _item('Rice', 'food', quantity: f, perPersonDaily: 0.5),
              ];
              final plan = planRations(items, householdSize: n, reliefDays: h);
              final best = _optimalCost(items, n, h);
              final label = 'n=$n h=$h water=$w food=$f';
              if (best == null) {
                expect(plan.feasible, isFalse, reason: label);
                expect(plan.shortItems, isNotEmpty, reason: label);
              } else {
                expect(plan.feasible, isTrue, reason: label);
                expect(plan.cost, closeTo(best, 1e-9), reason: label);
                _expectValidPlan(plan, items, n);
              }
            }
          }
        }
      }
    });

    test('a long plan stays fast and counts expanded states', () {
      final items = [
        _item('Water', 'water', quantity: 80),
        _item('Rice', 'food', quantity: 70),
      ];
      final watch = Stopwatch()..start();
      final plan = planRations(items, householdSize: 4, reliefDays: 30);
      watch.stop();
      expect(plan.feasible, isTrue);
      expect(plan.expanded, greaterThan(0));
      expect(watch.elapsedMilliseconds, lessThan(2000));
      _expectValidPlan(plan, items, 4);
    });

    test('rejects bad input', () {
      expect(
        () => planRations([], householdSize: 2, reliefDays: 0),
        throwsArgumentError,
      );
      expect(
        () => planRations([], householdSize: 0, reliefDays: 3),
        throwsArgumentError,
      );
    });
  });

  test('steps merge days with the same levels', () {
    const plan = RationPlan(
      reliefDays: 4,
      householdSize: 1,
      items: [],
      feasible: true,
      days: [
        RationDay(day: 1, waterPercent: 100, foodPercent: 100),
        RationDay(day: 2, waterPercent: 100, foodPercent: 100),
        RationDay(day: 3, waterPercent: 100, foodPercent: 75),
        RationDay(day: 4, waterPercent: 100, foodPercent: 75),
      ],
      cost: 1,
      expanded: 0,
      shortItems: [],
    );
    final steps = plan.steps;
    expect(steps.length, 2);
    expect(
      (steps[0].firstDay, steps[0].lastDay, steps[0].foodPercent),
      (1, 2, 100),
    );
    expect(
      (steps[1].firstDay, steps[1].lastDay, steps[1].foodPercent),
      (3, 4, 75),
    );
  });

  group('store getRationPlan', () {
    late DateTime clock;
    late LocalStore store;

    setUp(() {
      clock = DateTime(2026, 12, 10, 12);
      store = LocalStore(MemoryStorage(), now: () => clock);
    });

    Future<int> add(
      String name, {
      required int quantity,
      String icon = 'default',
      String category = 'Others',
      num? perPersonDaily,
      String? expiry,
    }) async {
      final s = await store.createSupply({
        'name': name,
        'quantity': quantity,
        'icon': icon,
        'category': category,
        'per_person_daily': ?perPersonDaily,
        'expiry_date': ?expiry,
      });
      return s.id;
    }

    test('null without water or food daily needs', () async {
      await add('Water', quantity: 5, icon: 'water');
      await add('Bandage', quantity: 5, category: 'Medical', perPersonDaily: 1);
      expect(await store.getRationPlan(), isNull);
    });

    test('groups water by icon and food by category', () async {
      final water = await add(
        'Water',
        quantity: 20,
        icon: 'water',
        category: 'Food',
        perPersonDaily: 1,
      );
      final rice = await add(
        'Rice',
        quantity: 20,
        icon: 'rice',
        category: 'Food',
        perPersonDaily: 0.5,
      );
      await add('Bandage', quantity: 5, category: 'Medical', perPersonDaily: 1);
      final plan = (await store.getRationPlan())!;
      final groups = {for (final i in plan.items) i.supplyId: i.group};
      expect(groups, {water: 'water', rice: 'food'});
    });

    test('uses household size and target days by default', () async {
      await store.updateSettings({'household_size': 2, 'target_days': 5});
      await add('Water', quantity: 8, icon: 'water', perPersonDaily: 1);
      final plan = (await store.getRationPlan())!;
      expect(plan.reliefDays, 5);
      expect(plan.householdSize, 2);
      expect(plan.cost, 3 * 4 / 4); // 16 of 20 quarters
    });

    test('accepts days until relief and checks the range', () async {
      await add('Water', quantity: 8, icon: 'water', perPersonDaily: 1);
      expect((await store.getRationPlan(reliefDays: 1))!.reliefDays, 1);
      expect(
        () => store.getRationPlan(reliefDays: 0),
        throwsA(isA<ApiException>()),
      );
      expect(
        () => store.getRationPlan(reliefDays: 31),
        throwsA(isA<ApiException>()),
      );
    });

    test('expired food counts as none', () async {
      await add(
        'Bread',
        quantity: 20,
        category: 'Food',
        perPersonDaily: 1,
        expiry: '2026-12-01',
      );
      final plan = (await store.getRationPlan())!;
      expect(plan.feasible, isFalse);
      expect(plan.shortItems.single.quantity, 0);
    });
  });
}
