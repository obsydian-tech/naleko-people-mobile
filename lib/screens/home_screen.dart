import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import '../api/api_client.dart';
import '../auth/auth_controller.dart';
import '../auth/auth_words.dart';
import '../auth/signed_in_user.dart';
import '../config/app_config.dart';
import '../device/camera.dart';
import '../device/files.dart';
import '../device/viewfinder.dart';
import '../device/push.dart';
import '../device/links.dart';
import '../help/compose_screen.dart';
import '../help/help_api.dart';
import '../help/help_scope.dart';
import '../help/help_tab.dart';
import '../hr/hr_documents_api.dart';
import '../hr/hr_home.dart';
import '../onboarding/employee_home.dart';
import '../onboarding/onboarding_api.dart';
import '../look.dart';
import '../me/details_holder.dart';
import '../me/me_page.dart';
import '../me/my_details.dart';
import '../me/panels.dart';
import 'account_panel.dart';
import 'phone_test.dart';

/// One document client per sign-in, made once and not on every redraw.
final _documentApis = Expando<HrDocumentsApi>();

/// The signed-in frame, one per role: an employee gets Home, Me and Help; HR
/// gets Home, Search, Batsi and Me. A tab with nothing behind it yet says so.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.auth,
    required this.user,
    required this.config,
    required this.look,
    this.api,
    this.hrApi,
    this.camera,
    this.viewfinder,
    this.files,
    this.detailsApi,
    this.helpApi,
    this.links,
  });

  final AuthController auth;
  final SignedInUser user;
  final AppConfig config;
  final LookController look;

  /// Only tests set these.
  final OnboardingApi? api;
  final HrDocumentsApi? hrApi;
  final Camera? camera;

  /// Only tests set these.
  final Viewfinder? viewfinder;
  final FileChooser? files;
  final MyDetailsApi? detailsApi;
  final HelpApi? helpApi;
  final LinkOpener? links;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  AuthController get auth => widget.auth;
  SignedInUser get user => widget.user;
  AppConfig get config => widget.config;
  LookController get look => widget.look;

  /// The last answer for Me and Bank: one per sign-in, kept here because the
  /// shell throws a tab away on every switch. Emptied on sign-out.
  late final MyDetailsHolder _holder = MyDetailsHolder(
    widget.detailsApi ??
        MyDetailsApi(
          client: ApiClient(config: config, tokenProvider: auth.idToken),
        ),
  );

  @override
  void initState() {
    super.initState();
    auth.addListener(_authChanged);
  }

  void _authChanged() {
    if (auth.status != AuthStatus.signedIn) _holder.clear();
  }

  @override
  void dispose() {
    auth.removeListener(_authChanged);
    _holder.dispose();
    super.dispose();
  }

  /// HR's document routes on their own server address; null when the build
  /// was given none.
  HrDocumentsApi? _documentsApi() => config.documentApiBaseUrl.isEmpty
      ? null
      : _documentApis[auth] ??= HrDocumentsApi(
          client: ApiClient(
            config: config.forDocuments,
            tokenProvider: auth.idToken,
          ),
        );

  @override
  Widget build(BuildContext context) {
    final hr = user.role == AppRole.hr;
    void account() => showAppSheet<void>(
      context,
      builder: (_) => AccountPanel(auth: auth, user: user, look: look),
    );
    AppPage page({
      String? title,
      bool mark = false,
      required List<Widget> children,
    }) => AppPage(
      title: title,
      mark: mark,
      initials: hr ? null : user.initials,
      accountLabel: appWords.account,
      onAccount: account,
      children: children,
    );
    final greeting = user.firstName.isEmpty
        ? appWords.home
        : '${appWords.hi} ${user.firstName}';
    final me = ShellTab(
      tab: AppTab(label: appWords.me, icon: AppIcons.user),
      builder: (context, _) => page(
        children: [
          if (hr) ...[
            _Who(user),
            const _NotYet(),
          ] else
            MePage(auth: auth, user: user, holder: _holder),
          PhoneTest(push: ApplePush(), camera: widget.camera ?? PhoneCamera()),
          if (hr) LookAndSignOut(auth: auth, look: look),
        ],
      ),
    );
    if (hr) {
      return AppShell(
        tabs: [
          ShellTab(
            tab: AppTab(label: appWords.home, icon: AppIcons.house),
            builder: (_, _) => HrHome(
              // A new person starts afresh.
              key: ValueKey(user.email),
              auth: auth,
              api: widget.hrApi ?? _documentsApi(),
              page: (title, children) =>
                  page(title: title, mark: true, children: children),
            ),
          ),
          ShellTab(
            tab: AppTab(label: appWords.search, icon: AppIcons.search),
            builder: (_, _) =>
                page(title: appWords.search, children: const [_NotYet()]),
          ),
          ShellTab(
            tab: AppTab(label: appWords.batsi, icon: AppIcons.sparkles),
            builder: (_, _) =>
                page(title: appWords.batsi, children: const [_NotYet()]),
          ),
          me,
        ],
      );
    }
    final links = widget.links ?? const PhoneLinks();
    return HelpScope(
      // A new person starts afresh.
      key: ValueKey(('help', user.email)),
      api:
          widget.helpApi ??
          HelpApi(
            client: ApiClient(config: config, tokenProvider: auth.idToken),
          ),
      builder: (context, help) {
        // Help is there unless the company has said it is closed.
        final helpOpen = help.open != false;
        const helpPlace = 2;
        return AppShell(
          tabs: [
            ShellTab(
              tab: AppTab(label: appWords.home, icon: AppIcons.house),
              builder: (context, open) {
                void ask() => openCompose(
                  context,
                  store: help,
                  links: links,
                  afterSend: () => open(helpPlace),
                );
                return page(
                  title: greeting,
                  mark: true,
                  children: [
                    HelpDoor(
                      ask: helpOpen ? ask : null,
                      child: EmployeeHome(
                        // A new person starts afresh.
                        key: ValueKey(user.email),
                        auth: auth,
                        api:
                            widget.api ??
                            OnboardingApi(
                              client: ApiClient(
                                config: config,
                                tokenProvider: auth.idToken,
                              ),
                            ),
                        camera: widget.camera ?? PhoneCamera(),
                        viewfinder: widget.viewfinder,
                        files: widget.files,
                        paused: user.companyPaused,
                      ),
                    ),
                    _Shortcuts(
                      openMe: () => open(1),
                      openBank: () => showBankPanel(
                        context,
                        MeScope(auth: auth, holder: _holder),
                      ),
                      ask: helpOpen ? ask : null,
                    ),
                  ],
                );
              },
            ),
            me,
            if (helpOpen)
              ShellTab(
                tab: AppTab(label: appWords.help, icon: AppIcons.messageCircle),
                builder: (context, _) => HelpTab(
                  store: help,
                  links: links,
                  page: (children) =>
                      page(title: appWords.helpTitle, children: children),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Top of Me: the person, centred.
class _Who extends StatelessWidget {
  const _Who(this.user);

  final SignedInUser user;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 8,
    children: [
      ExcludeSemantics(child: Avatar(user.initials, size: 92)),
      if (user.fullName.isNotEmpty)
        Semantics(
          header: true,
          child: Text(
            user.fullName,
            textAlign: TextAlign.center,
            style: AppText.title(context).copyWith(fontSize: 28),
          ),
        ),
      Text(
        user.email,
        textAlign: TextAlign.center,
        style: AppText.body(context)
            .copyWith(fontSize: 16, color: context.colors.subtle),
      ),
    ],
  );
}

/// Everyday jobs, one tap from Home.
class _Shortcuts extends StatelessWidget {
  const _Shortcuts({
    required this.openMe,
    required this.openBank,
    required this.ask,
  });

  final VoidCallback openMe;
  final VoidCallback openBank;

  /// Null: Help is not open, so there is no Ask HR tile.
  final VoidCallback? ask;

  @override
  Widget build(BuildContext context) {
    Widget soon(IconData icon, String label) => IconTile(
      icon: icon,
      label: label,
      onTap: () => showComingSoon(context, label),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        for (final tile in [
          soon(AppIcons.fileText, appWords.documents),
          IconTile(
            icon: AppIcons.landmark,
            label: appWords.bank,
            onTap: openBank,
          ),
          if (ask != null)
            IconTile(icon: AppIcons.send, label: appWords.askHr, onTap: ask),
          IconTile(icon: AppIcons.phone, label: appWords.myInfo, onTap: openMe),
        ])
          Expanded(child: tile),
      ],
    );
  }
}

class _NotYet extends StatelessWidget {
  const _NotYet();

  @override
  Widget build(BuildContext context) =>
      AppCard(child: Text(comingSoon, style: AppText.body(context)));
}
