/// What a signed-in person may do, worked out from the groups in the sign-in
/// token and nowhere else (NH-554, R-1). The names are the web's, exact: no
/// lower-casing, no guessing. No other file reads groups.
class Rights {
  const Rights({
    this.isHr = false,
    this.isEmployee = false,
    this.isManager = false,
    this.isAdmin = false,
    this.isRecruiter = false,
    this.canApproveOffers = false,
  });

  factory Rights.fromGroups(Iterable<String> groups) {
    final g = groups.toSet();
    final hr = g.contains('hr_staff');
    return Rights(
      isHr: hr,
      isEmployee: g.contains('employee'),
      isManager: g.contains('manager'),
      isAdmin: g.contains('admin'),
      isRecruiter: hr && g.contains('perm-recruitment'),
      canApproveOffers: g.contains('perm-approve-offers'),
    );
  }

  final bool isHr;
  final bool isEmployee;
  final bool isManager;
  final bool isAdmin;
  final bool isRecruiter;
  final bool canApproveOffers;

  /// At least one of the four roles (R-2). A `perm-*` group alone is not one.
  bool get hasRole => isHr || isEmployee || isManager || isAdmin;

  /// Someone who is not HR but has things waiting for them on Home: a manager,
  /// an admin, or anyone who may approve offers (R-3: HR keeps HR's own Home).
  bool get hasNeedsList => !isHr && (isManager || isAdmin || canApproveOffers);

  /// The whole set as one short text, so a change in any of it is seen.
  String get key => [
    if (isHr) 'hr',
    if (isEmployee) 'employee',
    if (isManager) 'manager',
    if (isAdmin) 'admin',
    if (isRecruiter) 'recruiter',
    if (canApproveOffers) 'approve',
  ].join('+');
}
