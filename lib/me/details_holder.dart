import 'package:flutter/foundation.dart';

import '../onboarding/onboarding_api.dart';
import 'my_details.dart';

/// The last answer for Me and the Bank panel: one per sign-in, shared by Home
/// and Me, in memory only. The tab is thrown away on every switch, so the
/// answer cannot live in the page. It is emptied on sign-out and when anyone
/// signs in (NH-542).
class MyDetailsHolder extends ChangeNotifier {
  MyDetailsHolder(this.api);

  final MyDetailsApi api;

  MyPage? page;
  bool loading = false;

  /// The last ask could not be answered; [page] (if any) is the older answer.
  bool failed = false;

  /// The server's words when there is no record for this sign-in.
  String? noRecord;

  /// Found out on saving: the person has left (until the next answer), or the
  /// company is paused (until sign-out). Kept after the panel closes.
  bool closedFound = false;
  bool pausedFound = false;

  void markClosed() {
    closedFound = true;
    _tell();
  }

  bool? _tokenPaused;

  /// A renewal brought a pause value (NH-554, A-19): used at once when it
  /// changed from what the sign-in said before. The first value seen only
  /// sets the mark; a pause found by a save stays until the token changes.
  void followPause(bool tokenPaused) {
    final before = _tokenPaused;
    _tokenPaused = tokenPaused;
    if (before == null || before == tokenPaused) return;
    pausedFound = tokenPaused;
    _tell();
  }

  void markPaused() {
    pausedFound = true;
    _tell();
  }

  int _asked = 0;
  bool _disposed = false;

  Future<void> refresh() async {
    final ask = ++_asked;
    loading = page == null;
    failed = false;
    noRecord = null;
    _tell();
    MyPage? got;
    String? none;
    try {
      got = await api.load();
    } on NoRecord catch (e) {
      none = e.words;
    } on Paused {
      // Reading is never switched off; treat as not reached.
    } catch (_) {
      // NotReached, or anything else: the original is never kept.
    }
    if (_disposed || ask != _asked) return;
    loading = false;
    if (got != null) {
      page = got;
      closedFound = false;
    } else if (none != null) {
      page = null;
      noRecord = none;
    } else {
      failed = true;
    }
    _tell();
  }

  /// A save went through: the row shows the new value at once.
  void applySaved(MyDetails details) {
    final old = page;
    if (old == null) return;
    page = MyPage(
      details: details,
      bankWaiting: old.bankWaiting,
      documents: old.documents,
    );
    _tell();
  }

  /// Sign-out, or another person: nothing of the first one stays.
  void clear() {
    _asked++;
    page = null;
    loading = false;
    failed = false;
    noRecord = null;
    closedFound = false;
    pausedFound = false;
    _tell();
  }

  void _tell() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _asked++;
    page = null;
    super.dispose();
  }
}
