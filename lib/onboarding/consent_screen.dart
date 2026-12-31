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
  bool _full = false;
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

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget section(String heading, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(heading, style: AppText.label(context)),
          const SizedBox(height: 2),
          Text(text, style: AppText.body(context)),
        ],
      ),
    );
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
            children: [for (final t in _notice.terms) section(t.term, t.text)],
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            key: const Key('full-notice'),
            onPressed: () => setState(() => _full = !_full),
            child: Text(onboardingWords.readFullNotice),
          ),
        ),
        if (_full) ...[
          Text(onboardingWords.noticeHeading, style: AppText.heading(context)),
          Text(
            '${onboardingWords.version} ${_notice.version}',
            style: AppText.small(context),
          ),
          for (final s in _notice.full) section(s.heading, s.text),
        ],
      ],
    );
  }
}
