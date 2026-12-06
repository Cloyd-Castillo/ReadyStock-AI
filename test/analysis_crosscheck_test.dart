import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ready_stock/data/forecast.dart';
import 'package:ready_stock/data/insights.dart';

// D5: the notebook (analysis/readystock_analysis.ipynb) re-writes the app's
// formulas in Python. It saves its numbers for the sample backup in
// analysis/output/app_crosscheck.json; this test recomputes them with the
// app's own functions, so the paper's numbers match what the app does.
void main() {
  final backup = jsonDecode(
    File('analysis/data/readystock_sample_backup.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final expected = jsonDecode(
    File('analysis/output/app_crosscheck.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final now = DateTime.parse(backup['exported_at'] as String);
  final supplies = (backup['supplies'] as List).cast<Map<String, dynamic>>();
  final history = (backup['usage_history'] as List)
      .cast<Map<String, dynamic>>();

  /// Real consumption only, as the store does: `used` deductions.
  List<UsageEvent> eventsFor(String uid) => [
    for (final h in history)
      if (h['supply_uid'] == uid &&
          h['type'] == 'used' &&
          h['source'] == 'adjust')
        UsageEvent(
          DateTime.parse(h['created_at'] as String),
          h['amount'] as int,
        ),
  ];

  test('both files are for the same export', () {
    expect(now.isUtc, isTrue);
    expect(DateTime.parse(expected['now'] as String), now);
  });

  test('daily usage rates match the notebook', () {
    final byName = {
      for (final item in (expected['items'] as List).cast<Map>())
        item['name']: item,
    };
    expect(byName.length, supplies.length);
    for (final s in supplies) {
      final events = eventsFor(s['uid'] as String);
      final want = byName[s['name']]!;
      expect(
        avgDailyUsage(events, now),
        closeTo(want['ma_rate'] as num, 1e-9),
        reason: '${s['name']} moving average',
      );
      final lr = regressionDailyUsage(events, now);
      if (want['lr_rate'] == null) {
        expect(lr, isNull, reason: '${s['name']} regression');
      } else {
        expect(
          lr,
          closeTo(want['lr_rate'] as num, 1e-9),
          reason: '${s['name']} regression',
        );
      }
    }
  });

  double? scoreOn(DateTime day, int Function(Map<String, dynamic>) quantity) {
    final settings = backup['settings'] as Map<String, dynamic>;
    return readinessScore(
      [
        for (final s in supplies)
          ReadinessItem(
            priority: s['priority'] as String,
            quantity: quantity(s),
            perPersonDaily: (s['per_person_daily'] as num?)?.toDouble(),
            isExpired:
                s['expiry_date'] != null &&
                DateTime.parse('${s['expiry_date']}T00:00:00Z').isBefore(day),
          ),
      ],
      householdSize: settings['household_size'] as int,
      targetDays: settings['target_days'] as int,
    );
  }

  test('the readiness score matches the notebook', () {
    final today = DateTime.utc(now.year, now.month, now.day);
    expect(
      scoreOn(today, (s) => s['quantity'] as int),
      closeTo(expected['readiness'] as num, 1e-9),
    );

    // A day after the typhoon, when several items were short.
    final short = expected['short_day'] as Map<String, dynamic>;
    final quantities = (short['quantities'] as Map).cast<String, num>();
    final score = scoreOn(
      DateTime.parse('${short['date']}T00:00:00Z'),
      (s) => quantities[s['name']]!.toInt(),
    );
    expect(score, lessThan(70));
    expect(score, closeTo(short['readiness'] as num, 1e-9));
  });
}
