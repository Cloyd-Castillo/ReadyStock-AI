// Pure formulas behind ReadyStock's supply insights: days of supply left,
// readiness score, waste risk, urgency, and unusual-deduction checks.
// No Flutter imports and no clock of its own, so every function is easy to test.

import 'dart:math' as math;

/// Priority labels as ordinal weights (Essential > Important > Others).
const Map<String, int> priorityWeight = {
  'Essential': 3,
  'Important': 2,
  'Others': 1,
};

/// Days of usage history averaged for the daily usage rate.
const int usageWindowDays = 7;

/// An item is flagged "running out soon" below this many days of supply.
const int forecastLowDays = 3;

/// Readiness below this score triggers a warning.
const double readinessWarningScore = 70;

/// Items expiring within this many days are checked for waste risk.
const int wasteCheckDays = 30;

/// Past deductions needed before a new deduction can be called unusual.
const int outlierMinSamples = 5;

/// A deduction is unusual when its z-score is above this (in absolute value).
/// 3 (owner decision C3, from the D5 notebook): at 2 the app asked on about 1
/// in 10 normal deductions; at 3 about 1 in 30, still catching most
/// extra-zero typing slips.
const double outlierZ = 3;

int weightOf(String priority) => priorityWeight[priority] ?? 1;

/// One real consumption event (a stock deduction) for an item.
class UsageEvent {
  const UsageEvent(this.at, this.amount);

  final DateTime at;
  final int amount;
}

/// Average units used per day over the last [window] days.
///
/// If the first usage is newer than [window] days, the average is taken over
/// the days since the first usage instead (at least 1), so a new item is not
/// underestimated. Returns 0 when there is no usage.
double avgDailyUsage(
  List<UsageEvent> events,
  DateTime now, {
  int window = usageWindowDays,
}) {
  if (events.isEmpty) return 0;
  final first = events.map((e) => e.at).reduce((a, b) => a.isBefore(b) ? a : b);
  final age = now.difference(first).inDays + 1;
  final k = math.max(1, math.min(age, window));
  final cutoff = now.subtract(Duration(days: k));
  final used = events
      .where((e) => e.at.isAfter(cutoff) && !e.at.isAfter(now))
      .fold<int>(0, (sum, e) => sum + e.amount);
  return used / k;
}

/// Days until [quantity] runs out at [rate] units per day.
/// Null when the rate is unknown (no usage), meaning "no estimate yet".
double? daysLeft(int quantity, double rate) =>
    rate <= 0 ? null : quantity / rate;

/// True when an item is estimated to run out in under [forecastLowDays].
bool isForecastLow(double? days) => days != null && days < forecastLowDays;

/// Units likely to expire before they are used:
/// W = max(0, q - r * E). An expired item (E <= 0) wastes everything left.
double wasteRisk(int quantity, double rate, int daysToExpiry) {
  final usable = rate * math.max(0, daysToExpiry);
  return math.max(0, quantity - usable).toDouble();
}

/// True when some units will expire unused within [wasteCheckDays].
bool isWasteRisk(int quantity, double rate, int? daysToExpiry) =>
    daysToExpiry != null &&
    daysToExpiry <= wasteCheckDays &&
    wasteRisk(quantity, rate, daysToExpiry) > 0;

/// Units an item needs to cover the household: R = n * u * T.
double requiredUnits(
  double perPersonDaily,
  int householdSize,
  int targetDays,
) => householdSize * perPersonDaily * targetDays;

/// One item's input to the readiness score.
class ReadinessItem {
  const ReadinessItem({
    required this.priority,
    required this.quantity,
    required this.perPersonDaily,
    this.isExpired = false,
  });

  final String priority;
  final int quantity;
  final double? perPersonDaily;
  final bool isExpired;
}

/// Readiness score from 0 to 100:
/// S = 100 * sum(w * min(1, q / R)) / sum(w).
///
/// Only items with a daily need per person count; expired items count as
/// empty. Null when no item has a daily need set.
double? readinessScore(
  List<ReadinessItem> items, {
  required int householdSize,
  required int targetDays,
}) {
  var weighted = 0.0;
  var totalWeight = 0;
  for (final item in items) {
    final u = item.perPersonDaily;
    if (u == null || u <= 0) continue;
    final required = requiredUnits(u, householdSize, targetDays);
    final quantity = item.isExpired ? 0 : item.quantity;
    final coverage = required <= 0 ? 1.0 : math.min(1.0, quantity / required);
    final w = weightOf(item.priority);
    weighted += w * coverage;
    totalWeight += w;
  }
  if (totalWeight == 0) return null;
  return 100 * weighted / totalWeight;
}

/// How urgently an item needs attention: U = w * max(0, 1 - D / T).
/// Zero when there is no estimate or the stock lasts the target days.
double urgency(String priority, double? daysLeft, int targetDays) {
  if (daysLeft == null || targetDays <= 0) return 0;
  return weightOf(priority) * (1 - daysLeft / targetDays).clamp(0.0, 1.0);
}

/// Disaster-mode ration: whole units per day so the stock lasts [targetDays].
int rationPerDay(int quantity, int targetDays) =>
    targetDays <= 0 ? quantity : quantity ~/ targetDays;

/// z = (x - mean) / sd, using the population standard deviation
/// (same as NumPy's default `np.std`). Null when there are fewer than two
/// samples or all samples are equal (sd = 0).
double? zScore(num x, List<num> samples) {
  if (samples.length < 2) return null;
  final mean = samples.fold<double>(0, (s, v) => s + v) / samples.length;
  final variance =
      samples.fold<double>(0, (s, v) => s + (v - mean) * (v - mean)) /
      samples.length;
  if (variance == 0) return null;
  return (x - mean) / math.sqrt(variance);
}

/// True when [amount] is much larger or smaller than this item's past
/// deductions. Needs at least [outlierMinSamples] past deductions.
bool isUnusualAmount(num amount, List<num> pastAmounts) {
  if (pastAmounts.length < outlierMinSamples) return false;
  final z = zScore(amount, pastAmounts);
  return z != null && z.abs() > outlierZ;
}

/// Whole units to buy to cover [shortfall], rounded up. Ignores floating
/// point noise, so 3.0000000000000004 is 3, not 4.
int wholeUnits(double shortfall) =>
    shortfall <= 0 ? 0 : (shortfall - 1e-9).ceil();
