import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import '../device/links.dart';
import '../device/privacy_cover.dart';
import 'help_store.dart';
import 'help_words.dart';

/// "Something private": who to speak to. Opening it makes one call, the read
/// of the contacts. No question, no words, no count and no log line.
Future<void> showPrivate(
  BuildContext context, {
  required HelpStore store,
  required LinkOpener links,
}) => showAppSheet<void>(
  context,
  builder: (_) => PrivacyCover(
    fill: false,
    child: _PrivatePanel(store: store, links: links),
  ),
);

class _PrivatePanel extends StatefulWidget {
  const _PrivatePanel({required this.store, required this.links});

  final HelpStore store;
  final LinkOpener links;

  @override
  State<_PrivatePanel> createState() => _PrivatePanelState();
}

class _PrivatePanelState extends State<_PrivatePanel> {
  bool _failed = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final found = await widget.store.api.contacts();
      if (!mounted || widget.store.isClosed) return;
      widget.store.contacts = found;
      setState(() => _loading = false);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final found = widget.store.contacts;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            helpWords.somethingPrivate,
            style: AppText.heading(context),
          ),
        ),
        const SizedBox(height: 14),
        if (_loading)
          const Center(child: AppSpinner())
        else if (_failed) ...[
          Text(helpWords.wrong, style: AppText.body(context)),
          const SizedBox(height: 10),
          BigButton(
            label: helpWords.tryAgain,
            style: BigButtonStyle.quiet,
            onPressed: _load,
          ),
        ] else if (found != null) ...[
          if (found.people.isEmpty)
            Text(helpWords.nobodyYet, style: AppText.body(context))
          else ...[
            Text(helpWords.peopleToSpeakTo, style: AppText.small(context)),
            const SizedBox(height: 8),
            for (final p in found.people) ...[
              AppCard(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: [
                    const LeadIcon(AppIcons.user),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          Text(p.name, style: AppText.strong(context)),
                          if (p.jobTitle != null)
                            Text(p.jobTitle!, style: AppText.small(context)),
                          if (!p.inHr)
                            Text(
                              helpWords.notInHr,
                              style: AppText.small(context),
                            ),
                          if (p.phone != null)
                            _Row(
                              icon: AppIcons.phone,
                              text: p.phone!,
                              onTap: () => widget.links.open(
                                Uri(
                                  scheme: 'tel',
                                  path: p.phone!.replaceAll(RegExp(r'\s'), ''),
                                ),
                              ),
                            ),
                          if (p.email != null)
                            _Row(
                              icon: AppIcons.inbox,
                              text: p.email!,
                              // Opens empty: no subject, no words.
                              onTap: () => widget.links.open(
                                Uri(scheme: 'mailto', path: p.email),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ],
          if (found.ccma) ...[
            const SizedBox(height: 6),
            AppCard(child: Text(helpWords.ccma, style: AppText.body(context))),
            const SizedBox(height: 8),
            BigButton(
              label: helpWords.goToCcma,
              style: BigButtonStyle.quiet,
              onPressed: () => widget.links.open(Uri.parse(ccmaAddress)),
            ),
          ],
        ],
        const SizedBox(height: 14),
        BigButton(
          label: helpWords.ok,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.text, required this.onTap});

  final IconData icon;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    semanticLabel: text,
    radius: 12,
    child: Container(
      constraints: const BoxConstraints(minHeight: 44),
      alignment: Alignment.centerLeft,
      child: Row(
        spacing: 10,
        children: [
          Icon(icon, size: 20, color: context.colors.accentInk),
          Expanded(child: Text(text, style: AppText.body(context))),
        ],
      ),
    ),
  );
}
