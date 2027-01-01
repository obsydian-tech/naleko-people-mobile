import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import '../alerts/alerts_controller.dart';
import '../alerts/alerts_off_row.dart';
import '../auth/auth_controller.dart';
import '../auth/auth_words.dart';
import '../auth/signed_in_user.dart';
import '../onboarding/signed_out_closes.dart';
import '../look.dart';

/// Opens from the initials: who is signed in, light or dark, and sign out.
class AccountPanel extends StatefulWidget {
  const AccountPanel({
    super.key,
    required this.auth,
    required this.user,
    required this.look,
    this.alerts,
    required this.company,
  });

  /// The company's name, under the person's; the email until it is read.
  final ValueListenable<String?> company;

  final AuthController auth;
  final SignedInUser user;
  final LookController look;
  final AlertsController? alerts;

  @override
  State<AccountPanel> createState() => _AccountPanelState();
}

class _AccountPanelState extends State<AccountPanel>
    with SignedOutCloses<AccountPanel> {
  @override
  AuthController get auth => widget.auth;

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        MergeSemantics(
          child: Row(
            children: [
              ExcludeSemantics(child: Avatar(user.initials)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (user.fullName.isNotEmpty)
                      Text(user.fullName, style: AppText.strong(context)),
                    ValueListenableBuilder(
                      valueListenable: widget.company,
                      builder: (context, company, _) => Text(
                        company ?? user.email,
                        key: const Key('home-email'),
                        style: AppText.small(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        LookAndSignOut(auth: auth, look: widget.look, alerts: widget.alerts),
      ],
    );
  }
}

/// Auto, Light or Dark, and sign out. In the account panel for employees; at
/// the bottom of Me for HR, who has no initials button in the prototype.
class LookAndSignOut extends StatelessWidget {
  const LookAndSignOut({
    super.key,
    required this.auth,
    required this.look,
    this.alerts,
  });

  final AuthController auth;
  final LookController look;

  /// Shows "Alerts are off" above the look choice when they are.
  final AlertsController? alerts;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      // Brings its own space below, so a hidden row leaves no gap.
      AlertsOffRow(alerts: alerts),
      ValueListenableBuilder(
        valueListenable: look,
        builder: (context, chosen, _) => AppSegments(
          choices: {
            ThemeMode.system: appWords.lookAuto,
            ThemeMode.light: appWords.lookLight,
            ThemeMode.dark: appWords.lookDark,
          },
          chosen: chosen,
          onChanged: look.choose,
        ),
      ),
      const SizedBox(height: 14),
      BigButton(
        key: const Key('sign-out'),
        label: appWords.signOut,
        icon: AppIcons.signOut,
        style: BigButtonStyle.quiet,
        onPressed: auth.signOut,
      ),
    ],
  );
}
