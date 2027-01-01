import 'dart:async';

import 'package:flutter/foundation.dart';

/// A job that an alert tap must not close or interrupt: the whole "Take photo"
/// flow, HR's decision on its way, a details form with changes in it
/// (NH-529, 5.4). The tap waits until every hold is let go.
class ProtectedWork extends ChangeNotifier {
  int _holds = 0;

  bool get busy => _holds > 0;

  Hold hold() {
    _holds++;
    return Hold._(this);
  }

  void _release() {
    _holds--;
    // Later, never in the middle of building or tearing down a screen.
    scheduleMicrotask(notifyListeners);
  }
}

class Hold {
  Hold._(this._work);

  final ProtectedWork _work;
  bool _held = true;

  void release() {
    if (!_held) return;
    _held = false;
    _work._release();
  }
}
