import 'package:flutter_test/flutter_test.dart';
import 'package:ready_stock/data/insights.dart';

void main() {
  final now = DateTime(2026, 12, 10, 12);
  DateTime daysAgo(num days) =>
      now.subtract(Duration(minutes: (days * 24 * 60).round()));

  group('avgDailyUsage', () {
    test('no usage gives a rate of 0', () {
      expect(avgDailyUsage([], now), 0);
    });

    test('averages over the last 7 days', () {
      final events = [
        for (var d = 1; d <= 10; d++) UsageEvent(daysAgo(d - 0.5), 2),
      ];
      // Events at 0.5..6.5 days ago are inside the window: 7 events x 2 = 14.
      expect(avgDailyUsage(events, now), closeTo(2, 1e-9));
    });

    test('ignores events older than the window', () {
      final events = [UsageEvent(daysAgo(20), 100), UsageEvent(daysAgo(1), 7)];
      expect(avgDailyUsage(events, now), closeTo(1, 1e-9));
    });

    test('cold start divides by days since first use', () {
      // First use 1.5 days ago -> k = 2 days.
      final events = [UsageEvent(daysAgo(1.5), 3), UsageEvent(daysAgo(0.5), 3)];
      expect(avgDailyUsage(events, now), closeTo(3, 1e-9));
    });

    test('a single use today counts as one day', () {
      expect(avgDailyUsage([UsageEvent(daysAgo(0.1), 4)], now), 4);
    });
  });

  group('daysLeft', () {
    test('null when there is no usage rate', () {
      expect(daysLeft(10, 0), isNull);
      expect(isForecastLow(null), isFalse);
    });

    test('quantity divided by rate', () {
      expect(daysLeft(10, 4), 2.5);
      expect(isForecastLow(2.5), isTrue);
      expect(isForecastLow(3), isFalse);
    });
  });

  group('wasteRisk', () {
    test('units left after using until expiry', () {
      expect(wasteRisk(10, 1, 4), 6);
      expect(isWasteRisk(10, 1, 4), isTrue);
    });

    test('no risk when usage clears the stock in time', () {
      expect(wasteRisk(10, 5, 4), 0);
      expect(isWasteRisk(10, 5, 4), isFalse);
    });

    test('expired stock is all waste', () {
      expect(wasteRisk(10, 3, -2), 10);
    });

    test('only flagged when expiring within 30 days', () {
      expect(isWasteRisk(100, 0, 60), isFalse);
      expect(isWasteRisk(100, 0, null), isFalse);
    });
  });

  group('readinessScore', () {
    test('null when no item has a daily need', () {
      final items = [
        const ReadinessItem(
          priority: 'Essential',
          quantity: 5,
          perPersonDaily: null,
        ),
      ];
      expect(readinessScore(items, householdSize: 4, targetDays: 3), isNull);
    });

    test('weights coverage by priority and caps each item at 100%', () {
      // R = 4 people x 1 per day x 3 days = 12 for both items.
      final items = [
        const ReadinessItem(
          priority: 'Essential', // w = 3, covered 24/12 -> capped at 1
          quantity: 24,
          perPersonDaily: 1,
        ),
        const ReadinessItem(
          priority: 'Others', // w = 1, covered 6/12 = 0.5
          quantity: 6,
          perPersonDaily: 1,
        ),
      ];
      final s = readinessScore(items, householdSize: 4, targetDays: 3)!;
      expect(s, closeTo(100 * (3 * 1 + 1 * 0.5) / 4, 1e-9)); // 87.5
    });

    test('expired items count as empty', () {
      final items = [
        const ReadinessItem(
          priority: 'Essential',
          quantity: 100,
          perPersonDaily: 1,
          isExpired: true,
        ),
      ];
      expect(readinessScore(items, householdSize: 4, targetDays: 3), 0);
    });
  });

  group('urgency', () {
    test('zero without an estimate or when stock lasts', () {
      expect(urgency('Essential', null, 3), 0);
      expect(urgency('Essential', 5, 3), 0);
    });

    test('higher for important items running out sooner', () {
      expect(urgency('Essential', 1.5, 3), closeTo(1.5, 1e-9)); // 3 x 0.5
      expect(urgency('Others', 1.5, 3), closeTo(0.5, 1e-9)); // 1 x 0.5
      expect(urgency('Important', 0, 3), 2);
    });
  });

  test('ration per day uses whole units', () {
    expect(rationPerDay(10, 3), 3);
    expect(rationPerDay(2, 3), 0);
  });

  group('zScore and unusual deductions', () {
    test('null with too few samples or zero spread', () {
      expect(zScore(5, [5]), isNull);
      expect(zScore(9, [2, 2, 2, 2, 2]), isNull);
      expect(isUnusualAmount(9, [2, 2, 2, 2, 2]), isFalse);
    });

    test('uses the population standard deviation', () {
      // mean 3, population sd sqrt(2): z(7) = 4 / sqrt(2)
      expect(zScore(7, [1, 2, 3, 4, 5]), closeTo(2.8284271, 1e-6));
    });

    test('needs at least 5 past deductions', () {
      expect(isUnusualAmount(50, [1, 2, 3, 4]), isFalse);
    });

    test('flags amounts far from the usual', () {
      final past = [4, 5, 6, 5, 4, 6];
      expect(isUnusualAmount(50, past), isTrue);
      expect(isUnusualAmount(5, past), isFalse);
    });

    test('the cutoff is |z| > 3 (C3)', () {
      expect(outlierZ, 3);
      // mean 3, population sd sqrt(2)
      const past = [1, 2, 3, 4, 5];
      expect(isUnusualAmount(7, past), isFalse); // z = 2.83
      expect(isUnusualAmount(8, past), isTrue); // z = 3.54
      expect(isUnusualAmount(0, past), isFalse); // z = -2.12
    });
  });
}
