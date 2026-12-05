import 'package:flutter_test/flutter_test.dart';
import 'package:ready_stock/data/forecast.dart';
import 'package:ready_stock/data/insights.dart';
import 'package:ready_stock/data/store.dart';

final _now = DateTime(2026, 12, 10, 12);

/// [amount] units used [ago] days before now.
UsageEvent _used(int ago, int amount) =>
    UsageEvent(_now.subtract(Duration(days: ago)), amount);

/// One event per day, from [days] - 1 days ago up to today.
List<UsageEvent> _daily(int days, int amount) => [
  for (var ago = days - 1; ago >= 0; ago--) _used(ago, amount),
];

void main() {
  group('fitLine', () {
    test('recovers an exact line', () {
      final fit = fitLine([0, 1, 2, 3], [2, 5, 8, 11])!;
      expect(fit.slope, closeTo(3, 1e-9));
      expect(fit.intercept, closeTo(2, 1e-9));
      expect(fit.predict(10), closeTo(32, 1e-9));
    });

    test('least squares on noisy points', () {
      // mean x = 2, mean y = 3, Sxy = 8, Sxx = 10
      final fit = fitLine([0, 1, 2, 3, 4], [1, 3, 2, 5, 4])!;
      expect(fit.slope, closeTo(0.8, 1e-9));
      expect(fit.intercept, closeTo(1.4, 1e-9));
    });

    test('null with fewer than 2 points or a single x', () {
      expect(fitLine([], []), isNull);
      expect(fitLine([1], [5]), isNull);
      expect(fitLine([2, 2, 2], [1, 2, 3]), isNull);
    });

    test('rejects lists of different lengths', () {
      expect(() => fitLine([0, 1], [1]), throwsArgumentError);
    });
  });

  group('cumulativeUsage', () {
    test('one point per day, carrying totals over quiet days', () {
      final series = cumulativeUsage([_used(2, 3), _used(0, 1)], _now);
      expect(series, [3, 3, 4]);
    });

    test('adds up several uses on the same day', () {
      expect(cumulativeUsage([_used(1, 2), _used(1, 3)], _now), [5, 5]);
    });

    test('ignores usage outside the window', () {
      final series = cumulativeUsage([_used(30, 9), _used(29, 1)], _now);
      expect(series.first, 1);
      expect(series.length, 30);
    });

    test('empty without usage in the window', () {
      expect(cumulativeUsage([], _now), isEmpty);
      expect(cumulativeUsage([_used(40, 5)], _now), isEmpty);
    });
  });

  group('regressionDailyUsage', () {
    test('learns a steady rate', () {
      expect(regressionDailyUsage(_daily(14, 2), _now), closeTo(2, 1e-9));
    });

    test('needs at least 10 distinct usage days', () {
      expect(regressionDailyUsage(_daily(9, 2), _now), isNull);
      expect(regressionDailyUsage(_daily(10, 2), _now), isNotNull);
    });

    test('several uses on one day count as one usage day', () {
      final events = [for (var i = 0; i < 12; i++) _used(0, 1)];
      expect(regressionDailyUsage(events, _now), isNull);
    });

    test('learns a rising rate from cumulative usage', () {
      // 1 a day for 7 days, then 3 a day for 5 days.
      final events = [
        for (var ago = 11; ago >= 5; ago--) _used(ago, 1),
        for (var ago = 4; ago >= 0; ago--) _used(ago, 3),
      ];
      // Cumulative 1..7, 10, 13, 16, 19, 22: Sxy = 268, Sxx = 143.
      expect(regressionDailyUsage(events, _now), closeTo(268 / 143, 1e-9));
    });
  });

  group('forecastDailyUsage', () {
    test('falls back to the moving average with little history', () {
      final events = [_used(2, 4), _used(1, 2), _used(0, 3)];
      expect(forecastDailyUsage(events, _now), avgDailyUsage(events, _now));
    });

    test('uses the regression with enough history', () {
      final events = [
        for (var ago = 11; ago >= 5; ago--) _used(ago, 1),
        for (var ago = 4; ago >= 0; ago--) _used(ago, 3),
      ];
      expect(
        forecastDailyUsage(events, _now),
        regressionDailyUsage(events, _now),
      );
      expect(
        forecastDailyUsage(events, _now),
        isNot(avgDailyUsage(events, _now)),
      );
    });

    test('is 0 without usage', () {
      expect(forecastDailyUsage([], _now), 0);
    });
  });

  group('meanAbsoluteError', () {
    test('averages absolute differences', () {
      expect(meanAbsoluteError([1, 2, 3], [2, 2, 1]), closeTo(1, 1e-9));
    });

    test('rejects empty or mismatched lists', () {
      expect(() => meanAbsoluteError([], []), throwsArgumentError);
      expect(() => meanAbsoluteError([1], [1, 2]), throwsArgumentError);
    });

    test('hold-out check: train on N-7 days, test on the last 7', () {
      // Steady 2 a day with small noise; the fitted line should predict the
      // last 7 cumulative totals within a unit on average.
      const amounts = [2, 3, 1, 2, 2, 3, 1, 2, 2, 3, 1, 2, 2, 3, 1, 2, 2, 3];
      final cumulative = <double>[];
      var total = 0.0;
      for (final a in amounts) {
        cumulative.add(total += a);
      }
      final train = cumulative.length - 7;
      final fit = fitLine([
        for (var t = 0; t < train; t++) t.toDouble(),
      ], cumulative.sublist(0, train))!;
      final predicted = [
        for (var t = train; t < cumulative.length; t++) fit.predict(t * 1.0),
      ];
      expect(
        meanAbsoluteError(cumulative.sublist(train), predicted),
        lessThan(1),
      );
    });
  });

  group('store uses the forecast', () {
    test('item insight uses the regression after 10 usage days', () async {
      var clock = DateTime(2026, 12, 1, 9);
      final store = LocalStore(MemoryStorage(), now: () => clock);
      final rice = await store.createSupply({'name': 'Rice', 'quantity': 100});
      for (var day = 0; day < 12; day++) {
        await store.deductStock(rice.id, day < 7 ? 1 : 3);
        if (day < 11) clock = clock.add(const Duration(days: 1));
      }

      final insight = await store.getItemInsight(rice.id);
      expect(insight.dailyUsage, closeTo(268 / 143, 1e-9));
      expect(insight.quantity, 78);
      expect(insight.daysLeft, closeTo(78 / (268 / 143), 1e-9));
    });

    test('item insight uses the moving average before that', () async {
      var clock = DateTime(2026, 12, 1, 9);
      final store = LocalStore(MemoryStorage(), now: () => clock);
      final rice = await store.createSupply({'name': 'Rice', 'quantity': 100});
      for (var day = 0; day < 3; day++) {
        await store.deductStock(rice.id, 2);
        if (day < 2) clock = clock.add(const Duration(days: 1));
      }

      final insight = await store.getItemInsight(rice.id);
      expect(insight.dailyUsage, closeTo(2, 1e-9)); // 6 units over 3 days
    });
  });
}
