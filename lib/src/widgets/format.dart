// Relative times and short counts for the comment list; internal.
// ignore_for_file: public_member_api_docs

import '../strings/strings.dart';

/// "3h ago", "منذ 3 ساعات", "yesterday"… for [time] seen at [now].
String relativeTime(DateTime time, DateTime now, ComntoStrings strings) {
  final elapsed = now.difference(time);
  if (elapsed.inMinutes < 1) return strings.timeNow;
  if (elapsed.inHours < 1) return strings.timeMinutes(elapsed.inMinutes);
  if (elapsed.inDays < 1) return strings.timeHours(elapsed.inHours);
  final days = elapsed.inDays;
  if (days == 1) return strings.timeYesterday;
  if (days < 7) return strings.timeDays(days);
  if (days < 30) return strings.timeWeeks(days ~/ 7);
  if (days < 365) return strings.timeMonths(days ~/ 30);
  return strings.timeYears(days ~/ 365);
}

/// 999, 1.2K, 12K, 1.5M.
String compactCount(int n) {
  if (n < 1000) return '$n';
  String short(double v) {
    final text = v >= 10 ? v.floor().toString() : v.toStringAsFixed(1);
    return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
  }

  // Rounded down, so a count never shows more than it is.
  if (n < 1000000) return '${short((n ~/ 100) / 10)}K';
  return '${short((n ~/ 100000) / 10)}M';
}
