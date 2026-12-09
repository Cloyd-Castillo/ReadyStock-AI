// F10: usage forecast by linear regression (pure Dart, no packages).
//
// The model learns each item's consumption rate from its own history: it fits
// a straight line to cumulative usage c(t) = b0 + b1 * t, where t is the day
// number. The slope b1 is the learned units-per-day rate.

import 'dart:math' as math;

import 'insights.dart';

/// Days of history the regression looks at.
const int regressionWindowDays = 30;

/// Distinct days with usage needed before the regression is trusted.
/// With fewer, the forecast falls back to the moving average (F1).
const int regressionMinUsageDays = 10;

/// A fitted line y = intercept + slope * x.
class LinearFit {
  final double intercept;
  final double slope;

  const LinearFit(this.intercept, this.slope);

  double predict(double x) => intercept + slope * x;
}

/// Ordinary least squares in closed form:
/// b1 = sum((x - mx)(y - my)) / sum((x - mx)^2), b0 = my - b1 * mx.
/// Null when there are fewer than 2 points or every x is the same.
LinearFit? fitLine(List<double> xs, List<double> ys) {
  if (xs.length != ys.length) {
    throw ArgumentError('xs and ys must have the same length');
  }
  final n = xs.length;
  if (n < 2) return null;
  final mx = xs.reduce((a, b) => a + b) / n;
  final my = ys.reduce((a, b) => a + b) / n;
  var sxy = 0.0;
  var sxx = 0.0;
  for (var i = 0; i < n; i++) {
    final dx = xs[i] - mx;
    sxy += dx * (ys[i] - my);
    sxx += dx * dx;
  }
  if (sxx == 0) return null;
  final slope = sxy / sxx;
  return LinearFit(my - slope * mx, slope);
}

/// Whole calendar days from [from] to [to], counted in [to]'s time zone.
int _calendarDays(DateTime from, DateTime to) {
  final a = to.isUtc ? from.toUtc() : from.toLocal();
  return DateTime.utc(
    to.year,
    to.month,
    to.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}

/// Cumulative units used per calendar day, from the first usage inside the
/// last [window] days up to today (day 0 = that first usage day).
/// Days without usage repeat the previous total. Empty when there is no
/// usage in the window.
List<double> cumulativeUsage(
  List<UsageEvent> events,
  DateTime now, {
  int window = regressionWindowDays,
}) {
  final perDay = <int, int>{}; // days ago -> units used that day
  for (final e in events) {
    final ago = _calendarDays(e.at, now);
    if (ago < 0 || ago >= window) continue;
    perDay[ago] = (perDay[ago] ?? 0) + e.amount;
  }
  if (perDay.isEmpty) return [];
  final oldest = perDay.keys.reduce(math.max);
  final out = <double>[];
  var total = 0.0;
  for (var ago = oldest; ago >= 0; ago--) {
    total += perDay[ago] ?? 0;
    out.add(total);
  }
  return out;
}

/// Learned units per day, max(0, slope), from the regression on cumulative
/// usage. Null when there are fewer than [minUsageDays] distinct days with
/// usage in the window, meaning "not enough data, use the moving average".
double? regressionDailyUsage(
  List<UsageEvent> events,
  DateTime now, {
  int window = regressionWindowDays,
  int minUsageDays = regressionMinUsageDays,
}) {
  final usageDays = events
      .where((e) => e.amount > 0)
      .map((e) => _calendarDays(e.at, now))
      .where((ago) => ago >= 0 && ago < window)
      .toSet();
  if (usageDays.length < minUsageDays) return null;
  final ys = cumulativeUsage(events, now, window: window);
  final xs = [for (var t = 0; t < ys.length; t++) t.toDouble()];
  final fit = fitLine(xs, ys);
  return fit == null ? null : math.max(0, fit.slope).toDouble();
}

/// Units used per day: the regression rate when there is enough history,
/// otherwise the moving average (F1).
double forecastDailyUsage(List<UsageEvent> events, DateTime now) =>
    regressionDailyUsage(events, now) ?? avgDailyUsage(events, now);

/// Mean absolute error between [actual] and [predicted] values.
/// Used to compare the regression with the moving average (F10 evaluation).
double meanAbsoluteError(List<double> actual, List<double> predicted) {
  if (actual.length != predicted.length || actual.isEmpty) {
    throw ArgumentError('Need two non-empty lists of the same length');
  }
  var sum = 0.0;
  for (var i = 0; i < actual.length; i++) {
    sum += (actual[i] - predicted[i]).abs();
  }
  return sum / actual.length;
}
