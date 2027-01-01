/// What one line on a manager's or admin's Home is.
enum NeedKind { feedback, decision, offer, request }

class NeedItem {
  const NeedItem({
    required this.kind,
    required this.id,
    required this.title,
    required this.detail,
    this.due,
    this.since,
  });

  final NeedKind kind;

  /// The server's id for the thing: with [kind] it says "the same item", so
  /// nothing is listed twice.
  final String id;
  final String title;
  final String detail;

  /// `due_at` (feedback and candidates).
  final DateTime? due;

  /// `stage_entered_at` (candidates) or `created_at` (requests).
  final DateTime? since;

  String get key => '${kind.name}:$id';
}

/// The order of A-11: what has a due date first, earliest first; then what
/// has a waiting-since date, longest waiting first; then the rest in the order
/// the server gave them (the offers list carries no date). Nothing is listed
/// twice.
List<NeedItem> orderNeeds(List<NeedItem> items) {
  final seen = <String>{};
  final once = [
    for (final i in items)
      if (seen.add(i.key)) i,
  ];
  final due = [
    for (final i in once)
      if (i.due != null) i,
  ]..sort((a, b) => a.due!.compareTo(b.due!));
  final waiting = [
    for (final i in once)
      if (i.due == null && i.since != null) i,
  ]..sort((a, b) => a.since!.compareTo(b.since!));
  final rest = [
    for (final i in once)
      if (i.due == null && i.since == null) i,
  ];
  return [...due, ...waiting, ...rest];
}
