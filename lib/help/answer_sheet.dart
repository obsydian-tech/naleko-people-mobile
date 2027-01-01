import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import '../api/api_client.dart';
import '../device/links.dart';
import '../device/privacy_cover.dart';
import 'help_api.dart';
import 'help_store.dart';
import 'help_words.dart';

/// One answer the company wrote. [onAsk] is given only when it is opened from
/// Help, where a quiet "Ask HR a question" sits under it and passes the answer
/// along as `after_item`.
Future<void> showAnswer(
  BuildContext context, {
  required HelpStore store,
  required LinkOpener links,
  required String id,
  void Function(String itemId)? onAsk,
}) => showAppSheet<void>(
  context,
  builder: (_) => PrivacyCover(
    fill: false,
    child: _AnswerPanel(store: store, links: links, id: id, onAsk: onAsk),
  ),
);

class _AnswerPanel extends StatefulWidget {
  const _AnswerPanel({
    required this.store,
    required this.links,
    required this.id,
    this.onAsk,
  });

  final HelpStore store;
  final LinkOpener links;
  final String id;
  final void Function(String itemId)? onAsk;

  @override
  State<_AnswerPanel> createState() => _AnswerPanelState();
}

class _AnswerPanelState extends State<_AnswerPanel> {
  Answer? _answer;
  bool _failed = false;
  bool _fileFailed = false;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final a = await widget.store.api.item(widget.id);
      if (!mounted || widget.store.isClosed) return;
      setState(() => _answer = a);
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.statusCode == 403) widget.store.closedNow();
      setState(() => _failed = true);
    }
  }

  Future<void> _openFile() async {
    if (_opening) return;
    setState(() {
      _opening = true;
      _fileFailed = false;
    });
    var ok = false;
    try {
      // The link is asked for at the tap, never earlier.
      final address = httpsOnly(await widget.store.api.fileLink(widget.id));
      if (address != null) ok = await widget.links.open(address);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _opening = false;
      _fileFailed = !ok;
    });
  }

  void _helped() {
    // If the call fails, nothing is said.
    widget.store.api.helped(widget.id).catchError((_) {});
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final a = _answer;
    final link = a == null ? null : httpsOnly(a.url);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(helpWords.answer, style: AppText.heading(context)),
        ),
        const SizedBox(height: 8),
        if (a == null && !_failed)
          const Center(child: AppSpinner())
        else if (a == null) ...[
          Text(helpWords.wrong, style: AppText.body(context)),
          const SizedBox(height: 10),
          BigButton(
            label: helpWords.tryAgain,
            style: BigButtonStyle.quiet,
            onPressed: _load,
          ),
        ] else ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Text(a.title, style: AppText.strong(context)),
                if ((a.kind == 'link' || a.kind == 'document'
                        ? (a.summary.isNotEmpty ? a.summary : a.words)
                        : a.words)
                    .isNotEmpty)
                  Text(
                    a.kind == 'link' || a.kind == 'document'
                        ? (a.summary.isNotEmpty ? a.summary : a.words)
                        : a.words,
                    style: AppText.body(context),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (a.kind == 'link' && link != null)
            BigButton(
              label: helpWords.openLink,
              style: BigButtonStyle.quiet,
              onPressed: () => widget.links.open(link),
            ),
          if (a.kind == 'document') ...[
            BigButton(
              label: helpWords.openFile,
              style: BigButtonStyle.quiet,
              busy: _opening,
              onPressed: _openFile,
            ),
            if (_fileFailed) ...[
              const SizedBox(height: 8),
              Semantics(
                liveRegion: true,
                child: Text(
                  helpWords.fileFailed,
                  style: AppText.small(context)
                      .copyWith(color: context.colors.warn),
                ),
              ),
            ],
          ],
          const SizedBox(height: 10),
          BigButton(label: helpWords.thatHelps, onPressed: _helped),
          if (widget.onAsk != null) ...[
            const SizedBox(height: 6),
            QuietLink(
              label: helpWords.askQuestion,
              onTap: () {
                Navigator.of(context).pop();
                widget.onAsk!(widget.id);
              },
            ),
          ],
        ],
      ],
    );
  }
}
