import 'package:material_ui/material_ui.dart';

import '../auth/auth_controller.dart';
import '../auth/auth_words.dart';
import '../ui/brand.dart';
import '../ui/icons.dart';
import '../ui/parts.dart';
import '../ui/theme.dart';

/// The mark and "Welcome" above the middle; the fields and the button at the
/// bottom, where a thumb reaches.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, required this.auth});

  final AuthController auth;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() => widget.auth.signIn(_email.text, _password.text);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, room) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: room.maxHeight),
              child: IntrinsicHeight(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: _welcome(context)),
                        Expanded(
                          child: ListenableBuilder(
                            listenable: widget.auth,
                            builder: (context, _) => _form(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _welcome(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        const BrandMark(),
        const SizedBox(height: 26),
        Semantics(
          header: true,
          child: Text(
            appWords.welcome,
            textAlign: TextAlign.center,
            style: AppText.title(context),
          ),
        ),
      ],
    ),
  );

  Widget _form(BuildContext context) {
    final problem = widget.auth.problem;
    final busy = widget.auth.busy;
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 28, 22, 26),
      child: AutofillGroup(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            AppField(
              label: appWords.email,
              fieldKey: const Key('email'),
              controller: _email,
              enabled: !busy,
              keyboardType: TextInputType.emailAddress,
              action: TextInputAction.next,
              autofillHints: const [AutofillHints.username],
            ),
            AppField(
              label: appWords.password,
              fieldKey: const Key('password'),
              controller: _password,
              enabled: !busy,
              obscure: true,
              action: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              onSubmitted: (_) => _submit(),
            ),
            if (problem != null)
              Semantics(
                liveRegion: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(AppIcons.alert, size: 20, color: context.colors.warn),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        signInWords[problem]!,
                        key: const Key('problem'),
                        style: AppText.body(context)
                            .copyWith(fontSize: 15, color: context.colors.warn),
                      ),
                    ),
                  ],
                ),
              ),
            BigButton(
              key: const Key('sign-in'),
              label: appWords.signIn,
              busy: busy,
              onPressed: _submit,
            ),
            QuietLink(
              label: appWords.forgotPassword,
              onTap: () => showComingSoon(context, appWords.resetPassword),
            ),
          ],
        ),
      ),
    );
  }
}
