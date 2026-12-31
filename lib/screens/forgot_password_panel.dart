import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import '../auth/auth_controller.dart';
import '../auth/auth_words.dart';
import '../device/privacy_cover.dart';

/// What the sign-in screen remembers about a code that was sent. Only the
/// email and the time, and only in memory: it goes when the app closes, after
/// a change, after any sign-in (the sign-in screen goes with it) and when the
/// email on the sign-in screen is no longer the one the code went to (NH-538).
class ResetMemory {
  String? _email;
  DateTime? _sentAt;

  static const lasts = Duration(hours: 1);

  void sent(String email, DateTime at) {
    _email = email.trim();
    _sentAt = at;
  }

  void forget() {
    _email = null;
    _sentAt = null;
  }

  DateTime? get sentAt => _sentAt;

  /// True when "Forgot password?" should open the code step again.
  bool opensCodeStep(String typed, DateTime now) {
    final at = _sentAt;
    if (at == null || _email == null || _email != typed.trim()) return false;
    final since = now.difference(at);
    return !since.isNegative && since < lasts;
  }
}

/// "Forgot password?": ask for a code, then set a new password with it.
/// Pops with the email when the password was changed.
class ForgotPasswordPanel extends StatefulWidget {
  const ForgotPasswordPanel({
    super.key,
    required this.auth,
    required this.memory,
    required this.email,
    required this.codeStep,
    required this.locked,
    this.onSent,
  });

  final AuthController auth;
  final ResetMemory memory;

  /// What was typed on the sign-in screen.
  final String email;

  /// Open at the code step, because a code was sent to [email] lately.
  final bool codeStep;

  /// True while a call runs, so the panel cannot be closed.
  final ValueNotifier<bool> locked;

  /// Called with the email when a code was sent to it.
  final ValueChanged<String>? onSent;

  @override
  State<ForgotPasswordPanel> createState() => _ForgotPasswordPanelState();
}

class _ForgotPasswordPanelState extends State<ForgotPasswordPanel>
    with WidgetsBindingObserver {
  static const _wait = Duration(seconds: 30);

  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _password = TextEditingController();
  late bool _codeStep = widget.codeStep;
  bool _hidden = true;
  bool _busy = false;
  String? _emailError;
  String? _codeError;
  String? _passwordError;
  String? _problem;
  String? _status;
  Timer? _ticker;

  /// The email the code step is about.
  late String _sentTo = widget.email.trim();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_codeStep) _startTicker();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    // Nothing typed stays behind.
    _code.clear();
    _password.clear();
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    setState(() {
      // The password goes back to dots when the app is no longer in front.
      if (state != AppLifecycleState.resumed) _hidden = true;
    });
  }

  int get _left {
    final at = widget.memory.sentAt;
    if (at == null) return 0;
    final ms =
        _wait.inMilliseconds - widget.auth.now.difference(at).inMilliseconds;
    // A clock moved back must not hold the link shut for long.
    if (ms > _wait.inMilliseconds) return 0;
    return ms <= 0 ? 0 : (ms / 1000).ceil();
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      if (_left == 0) _ticker?.cancel();
    });
  }

  void _setBusy(bool value) {
    _busy = value;
    widget.locked.value = value;
  }

  Future<void> _send() async {
    if (_busy) return;
    final email = _email.text.trim();
    setState(() {
      _problem = null;
      _emailError = null;
    });
    if (!AuthController.looksLikeEmail(email)) {
      setState(() => _emailError = signInWords[SignInProblem.badEmail]);
      return;
    }
    setState(() => _setBusy(true));
    final problem = await widget.auth.requestReset(email);
    if (!mounted) return;
    setState(() => _setBusy(false));
    if (problem != null) {
      setState(() => _problem = resetProblemWords[problem]);
      return;
    }
    widget.memory.sent(email, widget.auth.now);
    widget.onSent?.call(email);
    setState(() {
      _sentTo = email;
      _codeStep = true;
      _status = null;
      _codeError = _passwordError = null;
    });
    _startTicker();
  }

  Future<void> _sendAgain() async {
    if (_busy || _left > 0) return;
    setState(() {
      _problem = null;
      _status = null;
      _setBusy(true);
    });
    final problem = await widget.auth.requestReset(_sentTo);
    if (!mounted) return;
    setState(() => _setBusy(false));
    if (problem != null) {
      setState(() => _problem = resetProblemWords[problem]);
      return;
    }
    widget.memory.sent(_sentTo, widget.auth.now);
    setState(() => _status = resetWords.newCodeSent);
    _startTicker();
  }

  void _differentEmail() {
    if (_busy) return;
    widget.memory.forget();
    _ticker?.cancel();
    setState(() {
      _codeStep = false;
      _code.clear();
      _password.clear();
      _hidden = true;
      _problem = _status = _codeError = _passwordError = _emailError = null;
    });
  }

  Future<void> _change() async {
    if (_busy) return;
    final code = _code.text.trim();
    final password = _password.text;
    final rules = passwordRuleLines(password);
    String? passwordError;
    if (password.isEmpty) {
      passwordError = resetWords.passwordEmpty;
    } else if (rules.isNotEmpty) {
      passwordError = rules;
    } else if (password != password.trim()) {
      // The sign-in service refuses a password that starts or ends with a
      // space: say so before anything is sent.
      passwordError = resetWords.passwordGeneral;
    }
    final codeError = code.isEmpty
        ? resetWords.codeEmpty
        : RegExp(r'^\d{6}$').hasMatch(code)
        ? null
        : resetWords.codeSix;
    setState(() {
      _problem = _status = null;
      _codeError = codeError;
      _passwordError = passwordError;
    });
    if (codeError != null || passwordError != null) return;
    setState(() => _setBusy(true));
    final problem = await widget.auth.confirmReset(_sentTo, code, password);
    if (!mounted) return;
    setState(() => _setBusy(false));
    if (problem == null) {
      widget.memory.forget();
      // Only a change that worked lets the phone offer to save the password.
      TextInput.finishAutofillContext();
      Navigator.of(context).pop(_sentTo);
      return;
    }
    setState(() {
      switch (problem) {
        case ResetProblem.wrongCode:
          _codeError = resetProblemWords[problem];
        case ResetProblem.badPassword:
          _passwordError = resetProblemWords[problem];
        default:
          _problem = resetProblemWords[problem];
      }
    });
  }

  Widget _line(BuildContext context, String text, {Key? key, Color? color}) =>
      Semantics(
        liveRegion: true,
        child: Text(
          text,
          key: key,
          style: AppText.body(context)
              .copyWith(fontSize: 15, color: color ?? context.colors.warn),
        ),
      );

  @override
  Widget build(BuildContext context) => PrivacyCover(
    fill: false,
    child: _codeStep ? _codeColumn(context) : _emailColumn(context),
  );

  Widget _emailColumn(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 14,
    children: [
      Semantics(
        header: true,
        child: Text(resetWords.heading, style: AppText.heading(context)),
      ),
      Text(
        resetWords.lead,
        style: AppText.body(context).copyWith(color: context.colors.subtle),
      ),
      AppField(
        label: appWords.email,
        fieldKey: const Key('reset-email'),
        controller: _email,
        enabled: !_busy,
        keyboardType: TextInputType.emailAddress,
        action: TextInputAction.done,
        autofillHints: const [AutofillHints.email],
        error: _emailError,
        onSubmitted: (_) => _send(),
      ),
      if (_problem != null)
        _line(context, _problem!, key: const Key('reset-problem')),
      BigButton(
        key: const Key('reset-send'),
        label: resetWords.sendCode,
        busy: _busy,
        onPressed: _send,
      ),
    ],
  );

  Widget _codeColumn(BuildContext context) {
    final left = _left;
    return AutofillGroup(
      onDisposeAction: AutofillContextAction.cancel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Semantics(
            header: true,
            child: Text(
              resetWords.codeHeading,
              style: AppText.heading(context),
            ),
          ),
          Text(
            resetLead(_sentTo),
            style: AppText.body(context).copyWith(color: context.colors.subtle),
          ),
          AppField(
            label: resetWords.code,
            fieldKey: const Key('reset-code'),
            controller: _code,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            action: TextInputAction.next,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            error: _codeError,
          ),
          AppField(
            label: resetWords.newPassword,
            fieldKey: const Key('reset-password'),
            controller: _password,
            enabled: !_busy,
            obscure: _hidden,
            action: TextInputAction.done,
            autofillHints: const [AutofillHints.newPassword],
            help: resetWords.passwordHelp,
            error: _passwordError,
            onToggleObscure: () => setState(() => _hidden = !_hidden),
            revealLabel: resetWords.showPassword,
            hideLabel: resetWords.hidePassword,
            onSubmitted: (_) => _change(),
          ),
          if (_status != null)
            _line(
              context,
              _status!,
              key: const Key('reset-status'),
              color: context.colors.subtle,
            ),
          if (_problem != null)
            _line(context, _problem!, key: const Key('reset-problem')),
          BigButton(
            key: const Key('reset-change'),
            label: resetWords.changePassword,
            busy: _busy,
            onPressed: _change,
          ),
          QuietLink(
            label: left > 0
                ? '${resetWords.sendNewCode} (${left}s)'
                : resetWords.sendNewCode,
            onTap: left > 0 || _busy ? null : _sendAgain,
          ),
          QuietLink(
            label: resetWords.differentEmail,
            onTap: _busy ? null : _differentEmail,
          ),
          Text(
            resetWords.footer,
            textAlign: TextAlign.center,
            style: AppText.small(context),
          ),
        ],
      ),
    );
  }
}
