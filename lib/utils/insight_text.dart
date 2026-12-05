// Display text for forecast and readiness numbers (pure Dart).

/// "2" for 2.0, "1.5" for 1.5, "0.3" for 0.33.
String formatAmount(double value) => value == value.roundToDouble()
    ? value.toStringAsFixed(0)
    : value.toStringAsFixed(1);

/// "About 3 days", "About 1 day", "Less than a day", or "No usage yet".
String daysLeftText(double? days) {
  if (days == null) return 'No usage yet';
  if (days < 1) return 'Less than a day';
  final rounded = days.round();
  return rounded == 1 ? 'About 1 day' : 'About $rounded days';
}

/// "About 2 Packs a day", or "No usage yet".
String dailyUsageText(double rate, String unit) =>
    rate <= 0 ? 'No usage yet' : 'About ${formatAmount(rate)} $unit a day';

/// "72%".
String scoreText(double score) => '${score.round()}%';

/// "1 person" / "4 people".
String peopleText(int n) => n == 1 ? '1 person' : '$n people';

/// "1 day" / "3 days".
String dayCountText(int n) => n == 1 ? '1 day' : '$n days';
