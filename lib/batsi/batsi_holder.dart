import 'dart:async';

import 'package:flutter/widgets.dart';

import '../auth/auth_controller.dart';
import 'batsi_api.dart';
import 'batsi_controller.dart';

/// Whether the company has Ask Batsi on, as this sign-in last saw it.
enum BatsiAccess { unknown, on, off }

/// What [BatsiHolder] keeps for one sign-in: whether the tab is there, and the
/// one chat. Made when HR's frame appears and emptied at the moment the
/// sign-in ends or the person, company or rights change (NH-547, 4.8).
class BatsiHolder extends ChangeNotifier with WidgetsBindingObserver {
  BatsiHolder({
    required this.api,
    required this.auth,
    required this.isRecruiter,
    this.starter,
  }) : _identity = auth.user?.identity {
    chat = BatsiController(
      api: api,
      isLocked: () =>
          auth.status == AuthStatus.locked ||
          auth.status == AuthStatus.starting ||
          auth.relocked,
      onClosed: _closed,
      starter: starter,
    );
    auth.addListener(_authChanged);
    WidgetsBinding.instance.addObserver(this);
  }

  final BatsiApi api;
  final AuthController auth;

  /// HR with Recruitment rights: the recruitment question card may show.
  final bool isRecruiter;
  final Starter? Function()? starter;
  late final BatsiController chat;

  final String? _identity;
  bool _alive = true;
  bool _seenOn = false;
  bool _reading = false;

  BatsiAccess access = BatsiAccess.unknown;

  /// The company has Recruitment on (from the same read).
  bool recruitmentOn = false;

  bool get showTab => access == BatsiAccess.on;
  bool get canRecruit => isRecruiter && recruitmentOn;

  /// Reads the company's modules. A failed read, or one that cannot be
  /// understood, counts as "off" until Batsi has been seen on: then the tab
  /// stays, because an empty answer can be a failed read. Only the server's
  /// 403 closes it (NH-547, 4.1).
  Future<void> refresh() async {
    if (!_alive || _reading || _locked) return;
    _reading = true;
    final modules = await api.modules();
    _reading = false;
    if (!_alive) return;
    if (modules != null) recruitmentOn = modules.recruitment;
    if (modules != null && modules.askBatsi) {
      _seenOn = true;
      access = BatsiAccess.on;
      chat.clearOff();
    } else if (!_seenOn) {
      access = BatsiAccess.off;
    }
    notifyListeners();
  }

  bool get _locked =>
      auth.status == AuthStatus.locked ||
      auth.status == AuthStatus.starting ||
      auth.relocked;

  void _closed() {
    access = BatsiAccess.off;
    _seenOn = false;
    notifyListeners();
  }

  void _authChanged() {
    final changed =
        auth.status != AuthStatus.signedIn || auth.user?.identity != _identity;
    if (changed) {
      forget();
    }
  }

  /// Everything goes, at once: the chat, the typed words, the tab.
  void forget() {
    _seenOn = false;
    access = BatsiAccess.unknown;
    recruitmentOn = false;
    chat.forget();
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(refresh());
  }

  @override
  void dispose() {
    _alive = false;
    WidgetsBinding.instance.removeObserver(this);
    auth.removeListener(_authChanged);
    chat.dispose();
    super.dispose();
  }
}
