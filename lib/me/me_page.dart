import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import '../auth/auth_controller.dart';
import '../auth/signed_in_user.dart';
import '../device/privacy_cover.dart';
import '../onboarding/documents_flow.dart';
import 'details_holder.dart';
import 'me_words.dart';
import 'my_details.dart';
import 'panels.dart';

/// The employee's Me: who they are, and five rows that open panels (NH-542).
/// Asks again when it opens, when the app comes back to the front after being
/// out of sight, and after a save.
class MePage extends StatefulWidget {
  const MePage({
    super.key,
    required this.auth,
    required this.user,
    required this.holder,
    required this.documents,
  });

  final AuthController auth;
  final SignedInUser user;
  final MyDetailsHolder holder;

  /// The Documents panel and what it draws from: the same as on Home.
  final DocumentsFlow documents;

  @override
  State<MePage> createState() => _MePageState();
}

class _MePageState extends State<MePage> with WidgetsBindingObserver {
  bool _wasAway = false;

  MeScope get _scope => MeScope(auth: widget.auth, holder: widget.holder);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.holder.refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// "Comes back" means after being out of sight. The face prompt alone also
  /// ends in "resumed" and must not reload Me.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _wasAway = true;
    } else if (state == AppLifecycleState.resumed && _wasAway) {
      _wasAway = false;
      widget.holder.refresh();
    }
  }

  Future<void> _phoneAndAddress() async {
    final saved = await showPhoneAndAddressPanel(context, _scope);
    if (!mounted) return;
    if (saved == true) {
      showAppToast(context, meWords.saved);
      widget.holder.refresh();
    }
  }

  @override
  Widget build(BuildContext context) => PrivacyCover(
    fill: false,
    child: ListenableBuilder(
      listenable: widget.holder,
      builder: (context, _) {
        final h = widget.holder;
        final page = h.page;
        final name = page?.details.displayName.isNotEmpty == true
            ? page!.details.displayName
            : widget.user.fullName;
        final job = page?.details.jobTitle;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 20,
          children: [
            Column(
              spacing: 8,
              children: [
                ExcludeSemantics(child: Avatar(widget.user.initials, size: 92)),
                if (name.isNotEmpty)
                  Semantics(
                    header: true,
                    child: Text(
                      name,
                      textAlign: TextAlign.center,
                      style: AppText.title(context).copyWith(fontSize: 28),
                    ),
                  ),
                if (job != null)
                  Text(
                    job,
                    textAlign: TextAlign.center,
                    style: AppText.body(context)
                        .copyWith(fontSize: 16, color: context.colors.subtle),
                  ),
              ],
            ),
            if (page != null)
              ..._lists(context, page.details, page.documents)
            else if (h.noRecord != null)
              Text(h.noRecord!, style: AppText.body(context))
            else if (h.failed)
              Column(
                spacing: 12,
                children: [
                  Text(meWords.loadFailed, style: AppText.body(context)),
                  BigButton(
                    label: meWords.tryAgain,
                    style: BigButtonStyle.quiet,
                    onPressed: h.refresh,
                  ),
                ],
              )
            else
              const Center(child: AppSpinner()),
          ],
        );
      },
    ),
  );

  List<Widget> _lists(BuildContext context, MyDetails d, String? documents) {
    String dots(Hidden h, String dots) => h.held && (h.last4 ?? '').isNotEmpty
        ? '$dots ${h.last4}'
        : meWords.missing;
    final contact = d.contacts.isEmpty ? null : d.contacts.first.shortLine;
    return [
      AppList(
        children: [
          AppListItem(
            key: const Key('row-bank'),
            icon: AppIcons.landmark,
            title: meWords.bank,
            subtitle: dots(d.bank, '••••'),
            onTap: () => showBankPanel(context, _scope),
          ),
          AppListItem(
            key: const Key('row-id'),
            icon: AppIcons.idCard,
            title: meWords.idAndTax,
            subtitle: dots(d.idNumber, '•••••'),
            onTap: () => showIdAndTaxPanel(context, _scope),
          ),
          AppListItem(
            key: const Key('row-documents'),
            icon: AppIcons.fileText,
            title: meWords.documents,
            subtitle: documents,
            onTap: () => widget.documents.openPanel(context),
          ),
        ],
      ),
      AppList(
        children: [
          AppListItem(
            key: const Key('row-phone'),
            icon: AppIcons.phone,
            title: meWords.phoneAndAddress,
            subtitle: d.phone ?? meWords.missing,
            onTap: _phoneAndAddress,
          ),
          AppListItem(
            key: const Key('row-emergency'),
            icon: AppIcons.user,
            title: meWords.emergencyContact,
            subtitle: (contact == null || contact.isEmpty)
                ? meWords.noContacts
                : contact,
            onTap: () => showEmergencyPanel(context, _scope),
          ),
        ],
      ),
    ];
  }
}
