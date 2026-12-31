import 'package:material_ui/material_ui.dart';

import '../auth/auth_controller.dart';
import '../auth/auth_words.dart';
import '../auth/signed_in_user.dart';
import '../onboarding/signed_out_closes.dart';
import '../ui/icons.dart';
import '../ui/look.dart';
import '../ui/parts.dart';
import '../ui/theme.dart';

/// Opens from the initials: who is signed in, light or dark, and sign out.
class AccountPanel extends StatefulWidget {
  const AccountPanel({
    super.key,
    required this.auth,
    required this.user,
    required this.look,
  });

  final AuthController auth;
  final SignedInUser user;
  final LookController look;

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
                    Text(
                      user.email,
                      key: const Key('home-email'),
                      style: AppText.small(context),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        LookAndSignOut(auth: auth, look: widget.look),
      ],
    );
  }
}

/// Auto, Light or Dark, and sign out. In the account panel for employees; at
/// the bottom of Me for HR, who has no initials button in the prototype.
class LookAndSignOut extends StatelessWidget {
  const LookAndSignOut({super.key, required this.auth, required this.look});

  final AuthController auth;
  final LookController look;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 14,
    children: [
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
