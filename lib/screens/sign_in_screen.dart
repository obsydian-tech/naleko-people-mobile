import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import '../auth/auth_controller.dart';
import '../auth/auth_words.dart';
import 'forgot_password_panel.dart';
import 'welcome_layout.dart';

/// Email, password and Sign in.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, required this.auth});

  final AuthController auth;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _reset = ResetMemory();
  final _resetBusy = ValueNotifier<bool>(false);

  /// "Your password is changed..." until the person types or signs in.
  bool _changed = false;
  String _changedEmail = '';

  @override
  void initState() {
    super.initState();
    _email.addListener(_typed);
    _password.addListener(_typed);
  }

  void _typed() {
    if (!_changed) return;
    if (_password.text.isNotEmpty || _email.text != _changedEmail) {
      setState(() => _changed = false);
    }
  }

  /// A code went to [email]: the sign-in screen shows it too, so reopening
  /// the panel finds the same email and goes straight to the code step.
  void _codeSentTo(String email) => _email.text = email;

  Future<void> _forgot() async {
    final typed = _email.text.trim();
    final codeStep = _reset.opensCodeStep(typed, widget.auth.now);
    final email = await showAppSheet<String>(
      context,
      locked: _resetBusy,
      builder: (_) => ForgotPasswordPanel(
        auth: widget.auth,
        memory: _reset,
        email: typed,
        codeStep: codeStep,
        locked: _resetBusy,
        onSent: _codeSentTo,
      ),
    );
    if (email == null || !mounted) return;
    _password.clear();
    _email.text = email;
    widget.auth.clearProblem();
    setState(() {
      _changed = true;
      _changedEmail = email;
    });
  }

  @override
  void dispose() {
    _resetBusy.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    if (_changed) setState(() => _changed = false);
    widget.auth.signIn(_email.text, _password.text);
  }

  @override
  Widget build(BuildContext context) => WelcomeLayout(
    actions: ListenableBuilder(
      listenable: widget.auth,
      builder: (context, _) => _form(context),
    ),
  );

  Widget _form(BuildContext context) {
    final problem = widget.auth.problem;
    final busy = widget.auth.busy;
    return AutofillGroup(
      child: Column(
        mainAxisSize: MainAxisSize.min,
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
          if (_changed && problem == null)
            Semantics(
              liveRegion: true,
              child: Text(
                resetWords.changed,
                key: const Key('password-changed'),
                style: AppText.body(context)
                    .copyWith(fontSize: 15, color: context.colors.subtle),
              ),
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
          QuietLink(label: appWords.forgotPassword, onTap: _forgot),
        ],
      ),
    );
  }
}
