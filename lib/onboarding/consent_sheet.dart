import 'package:material_ui/material_ui.dart';

import '../auth/auth_controller.dart';
import '../ui/parts.dart';
import '../ui/theme.dart';
import 'onboarding_api.dart';
import 'signed_out_closes.dart';
import 'words.dart';

/// The declaration and consent form, in the server's own words. Closes itself
/// once the acceptance is saved.
class ConsentSheet extends StatefulWidget {
  const ConsentSheet({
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
  State<ConsentSheet> createState() => _ConsentSheetState();
}

class _ConsentSheetState extends State<ConsentSheet>
    with SignedOutCloses<ConsentSheet> {
  late Notice _notice = widget.notice;
  bool _ticked = false;
  bool _full = false;
  bool _sending = false;
  String? _problem;

  @override
  AuthController get auth => widget.auth;

  Future<void> _accept() async {
    if (_sending) return;
    if (!_ticked) {
      setState(() => _problem = onboardingWords.unticked);
      return;
    }
    setState(() {
      _sending = true;
      _problem = null;
    });
    String? problem;
    try {
      await widget.api.accept(_notice.version);
      if (mounted) Navigator.of(context).pop();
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
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(heading, style: AppText.label(context)),
          const SizedBox(height: 2),
          Text(text, style: AppText.body(context)),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(_notice.title, style: AppText.heading(context)),
        ),
        const SizedBox(height: 8),
        Text(_notice.intro, style: AppText.body(context)),
        const SizedBox(height: 16),
        for (final t in _notice.terms) section(t.term, t.text),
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
          const SizedBox(height: 10),
          for (final s in _notice.full) section(s.heading, s.text),
        ],
        CheckboxListTile(
          key: const Key('agree'),
          value: _ticked,
          onChanged: _sending
              ? null
              : (v) => setState(() {
                  _ticked = v ?? false;
                  _problem = null;
                }),
          title: Text(onboardingWords.agree, style: AppText.body(context)),
          subtitle: Text(
            onboardingWords.agreeNeeded,
            style: AppText.small(context),
          ),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
        ),
        if (_problem != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              _problem!,
              style: AppText.small(context).copyWith(color: c.warn),
            ),
          ),
          const SizedBox(height: 8),
        ],
        BigButton(
          key: const Key('accept'),
          label: onboardingWords.accept,
          onPressed: _sending ? null : _accept,
        ),
      ],
    );
  }
}
