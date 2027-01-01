import 'package:flutter/foundation.dart';

import '../auth/rights.dart';
import 'needs_item.dart';
import 'needs_reads.dart';

/// What a manager's or admin's Home holds: the waiting things, and whether
/// anything could not be read (NH-554, A-13 to A-15). One per signed-in
/// person, company and set of rights; [forget] empties it the moment any of
/// those changes.
class NeedsController extends ChangeNotifier {
  NeedsController({
    required this.reads,
    required this.rights,
    required this.stillMine,
  });

  final NeedsReads reads;
  final Rights rights;

  /// False once the person, the company or a right has changed: an answer that
  /// comes after that is thrown away (A-22).
  final bool Function() stillMine;

  /// Null until the first read has finished.
  List<NeedItem>? items;

  /// Something could not be read. While true, Home never says "nothing".
  bool missing = false;
  bool loading = false;
  int _asked = 0;
  bool _dead = false;

  bool get loaded => items != null;

  Future<void> load() async {
    final ask = ++_asked;
    loading = true;
    notifyListeners();
    var gap = false;
    final parts = <Future<PartAnswer>>[];

    // Independent of Recruitment: an employee's change requests.
    if (rights.isAdmin) parts.add(reads.requests());

    // Recruitment parts need the company's modules first.
    if (rights.isManager || rights.canApproveOffers) {
      final on = await reads.recruitmentOn();
      if (on == null) {
        gap = true;
      } else if (on) {
        if (reads.recruitment == null) {
          gap = true;
        } else {
          if (rights.isManager) {
            parts.add(reads.feedback());
            parts.add(reads.decisions());
          }
          if (rights.canApproveOffers) parts.add(reads.offers());
        }
      }
    }
    final answers = await Future.wait(parts);
    if (_dead || ask != _asked || !stillMine()) return;
    final all = <NeedItem>[];
    for (final a in answers) {
      all.addAll(a.items);
      if (a.missing) gap = true;
    }
    items = orderNeeds(all);
    missing = gap;
    loading = false;
    notifyListeners();
  }

  /// The person, the company or a right changed: nothing kept stays.
  void forget() {
    _asked++;
    items = null;
    missing = false;
    loading = false;
    if (!_dead) notifyListeners();
  }

  @override
  void dispose() {
    _dead = true;
    _asked++;
    super.dispose();
  }
}
