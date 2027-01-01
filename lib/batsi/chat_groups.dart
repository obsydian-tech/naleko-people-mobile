import 'batsi_models.dart';
import 'batsi_words.dart';

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// The calendar day as a number of days, so two days can be told apart
/// whatever the hour: the phone's own time, as the prototype has it.
int _days(DateTime d) {
  final local = d.toLocal();
  return DateTime.utc(
        local.year,
        local.month,
        local.day,
      ).millisecondsSinceEpoch ~/
      86400000;
}

/// "Today", "Yesterday", "Previous 7 days", then the month ("January 2027").
String groupOf(DateTime? updated, DateTime now) {
  if (updated == null) return batsiWords.today2;
  final back = _days(now) - _days(updated);
  if (back <= 0) return batsiWords.today2;
  if (back == 1) return batsiWords.yesterday;
  if (back <= 7) return batsiWords.previous7;
  final l = updated.toLocal();
  return '${_months[l.month - 1]} ${l.year}';
}

/// Newest first, under their headings, in the order the headings first appear.
List<(String, List<ChatHead>)> groupChats(List<ChatHead> chats, DateTime now) {
  final sorted = [...chats]
    ..sort((a, b) {
      final x = a.updated, y = b.updated;
      if (x == null || y == null) return x == null ? (y == null ? 0 : 1) : -1;
      return y.compareTo(x);
    });
  final out = <(String, List<ChatHead>)>[];
  for (final c in sorted) {
    final name = groupOf(c.updated, now);
    final at = out.indexWhere((g) => g.$1 == name);
    if (at < 0) {
      out.add((name, [c]));
    } else {
      out[at].$2.add(c);
    }
  }
  return out;
}
