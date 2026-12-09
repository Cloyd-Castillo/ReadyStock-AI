// Display text for forecast and readiness numbers (pure Dart).

import 'strings.dart';

/// "2" for 2.0, "1.5" for 1.5, "0.3" for 0.33.
String formatAmount(double value) => value == value.roundToDouble()
    ? value.toStringAsFixed(0)
    : value.toStringAsFixed(1);

/// "About 3 days", "About 1 day", "Less than a day", or "No usage yet".
String daysLeftText(double? days) {
  if (days == null) return tr('insight.noUsage');
  if (days < 1) return tr('insight.lessThanDay');
  return trCount('insight.aboutDays', days.round());
}

/// "About 2 Packs a day", or "No usage yet".
String dailyUsageText(double rate, String unit) => rate <= 0
    ? tr('insight.noUsage')
    : tr('insight.perDay', {
        'amount': formatAmount(rate),
        'unit': trLabel(unit),
      });

/// "72%".
String scoreText(double score) => '${score.round()}%';

/// "1 person" / "4 people".
String peopleText(int n) => trCount('count.people', n);

/// "1 day" / "3 days".
String dayCountText(int n) => trCount('count.days', n);
