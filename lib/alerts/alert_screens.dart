import 'alert_kinds.dart';

/// What the signed-in frame offers the alerts: the screens they can open.
/// Implemented once, by Home. Written as an interface so tests can watch it.
abstract class AlertScreens {
  /// Closes the panels that may be closed and shows Home.
  void goHome();

  /// That very screen is already open for that id: it stays as it is.
  bool isAlreadyOpen(AlertOpens what, String id);

  /// Reads fresh, then opens [what]. Anything that does not hold today ends on
  /// Home with nothing said.
  Future<void> open(AlertOpens what, String id);

  /// HR's face check was not passed: "The ID stays closed until ...".
  void stayClosed();

  /// An alert arrived while the app is open: read Home again.
  void refreshHome();
}
