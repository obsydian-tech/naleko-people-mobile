import '../auth/signed_in_user.dart';

/// What opens for a kind of alert. The screens do the opening
/// (lib/alerts/alert_screens.dart); this file only says which.
enum AlertOpens {
  /// HR: that ID, in the check panel.
  idToCheck,

  /// Employee: the camera for the ID, with HR's reason on it.
  idPhoto,

  /// Employee: Home with the Documents panel open.
  documentsPanel,
}

/// One kind of alert: who it is for, the name of the id it carries, and what a
/// tap opens.
class AlertKind {
  const AlertKind(this.kind, this.role, this.idName, this.opens);

  final String kind;
  final AppRole role;
  final String idName;
  final AlertOpens opens;
}

/// The one list. NH-543 step C adds `hr_replied` here and nowhere else; the
/// waiting tap, the face check, the sign-in and the closing of panels are
/// written once around it.
const alertKinds = <AlertKind>[
  AlertKind('id_waiting', AppRole.hr, 'document_id', AlertOpens.idToCheck),
  AlertKind('id_sent_back', AppRole.employee, 'document_id', AlertOpens.idPhoto),
  AlertKind(
    'id_accepted',
    AppRole.employee,
    'document_id',
    AlertOpens.documentsPanel,
  ),
];

AlertKind? alertKindFor(String? kind, [List<AlertKind> list = alertKinds]) {
  for (final k in list) {
    if (k.kind == kind) return k;
  }
  return null;
}
