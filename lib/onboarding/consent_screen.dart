import 'package:material_ui/material_ui.dart';

import '../auth/auth_controller.dart';
import '../ui/icons.dart';
import '../ui/parts.dart';
import '../ui/theme.dart';
import 'flow_page.dart';
import 'onboarding_api.dart';
import 'signed_out_closes.dart';
import 'words.dart';

/// "Before you upload": the declaration and consent, in the server's own
/// words. Closes with true once the acceptance is saved.
class ConsentScreen extends StatefulWidget {
  const ConsentScreen({
    super.key,
    required this.auth,
    required this.api,
    required this.notice,
    required this.onPaused,
  });

  final AuthController auth;
  final OnboardingApi api;
  final Notice notice;
  final VoidCallback onPaused;

  @override
  State<ConsentScreen> createState() => _ConsentScreenState();
}

class _ConsentScreenState extends State<ConsentScreen>
    with SignedOutCloses<ConsentScreen> {
  late Notice _notice = widget.notice;
  bool _ticked = false;
  bool _sending = false;
  String? _problem;

  @override
  AuthController get auth => widget.auth;

  Future<void> _accept() async {
    if (_sending || !_ticked) return;
    setState(() {
      _sending = true;
      _problem = null;
    });
    String? problem;
    try {
      await widget.api.accept(_notice.version);
      if (mounted) Navigator.of(context).pop(true);
      return;
    } on NoticeChanged {
      // Show the new words, unticked.
      try {
        final fresh = await widget.api.load();
        _notice = fresh.notice;
        _ticked = false;
        problem = onboardingWords.noticeChanged;
      } catch (_) {
        problem = onboardingWords.offline;
      }
    } on Paused {
      widget.onPaused();
      if (mounted) Navigator.of(context).pop();
      return;
    } on Refused catch (e) {
      problem = e.words;
    } catch (_) {
      problem = onboardingWords.offline;
    }
    if (!mounted) return;
    setState(() {
      _sending = false;
      _problem = problem;
    });
  }

  /// The full notice opens over the form, so the person keeps their place.
  Future<void> _openFull() => showAppSheet<void>(
    context,
    builder: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            onboardingWords.noticeHeading,
            style: AppText.heading(ctx),
          ),
        ),
        Text(
          '${onboardingWords.version} ${_notice.version}',
          style: AppText.small(ctx),
        ),
        const SizedBox(height: 10),
        for (final s in _notice.full)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(s.heading, style: AppText.label(ctx)),
                const SizedBox(height: 2),
                Text(s.text, style: AppText.body(ctx)),
              ],
            ),
          ),
        BigButton(
          key: const Key('notice-back'),
          label: onboardingWords.back,
          onPressed: () => Navigator.of(ctx).pop(),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return FlowPage(
      onBack: () => Navigator.of(context).maybePop(),
      footer: [
        AppCheckbox(
          key: const Key('agree'),
          label: onboardingWords.agree,
          value: _ticked,
          onChanged: _sending
              ? null
              : (v) => setState(() {
                  _ticked = v;
                  _problem = null;
                }),
        ),
        if (_problem != null)
          Semantics(
            liveRegion: true,
            child: Text(
              _problem!,
              style: AppText.small(context).copyWith(color: c.warn),
            ),
          ),
        BigButton(
          key: const Key('accept'),
          label: onboardingWords.accept,
          icon: AppIcons.camera,
          busy: _sending,
          onPressed: _ticked ? _accept : null,
        ),
      ],
      children: [
        Semantics(
          header: true,
          child: Text(
            onboardingWords.beforeUpload,
            style: AppText.title(context),
          ),
        ),
        Text(_notice.intro, style: AppText.body(context)),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, t) in _notice.terms.indexed) ...[
                if (i > 0) Divider(height: 17, color: c.line),
                Text(
                  t.term,
                  style: AppText.label(context).copyWith(fontSize: 16),
                ),
                const SizedBox(height: 2),
                Text(t.text, style: AppText.small(context)),
              ],
            ],
          ),
        ),
        QuietLink(
          key: const Key('full-notice'),
          label: onboardingWords.readFullNotice,
          onTap: _openFull,
        ),
      ],
    );
  }
}
