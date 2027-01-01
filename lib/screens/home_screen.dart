import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import 'dart:async';

import 'package:flutter/scheduler.dart';

import '../alerts/alert_kinds.dart';
import '../alerts/alert_screens.dart';
import '../alerts/alerts_controller.dart';
import '../api/api_client.dart';
import '../auth/auth_controller.dart';
import '../auth/auth_words.dart';
import '../auth/signed_in_user.dart';
import '../batsi/batsi_api.dart';
import '../batsi/batsi_holder.dart';
import '../batsi/batsi_screen.dart';
import '../config/app_config.dart';
import '../device/camera.dart';
import '../device/files.dart';
import '../device/pdf_preview.dart';
import '../device/viewfinder.dart';
import '../device/links.dart';
import '../help/compose_screen.dart';
import '../help/help_api.dart';
import '../help/help_scope.dart';
import '../help/help_store.dart';
import '../help/help_tab.dart';
import '../hr/hr_documents_api.dart';
import '../hr/hr_home.dart';
import '../hr/hr_words.dart';
import '../onboarding/documents_flow.dart';
import '../onboarding/employee_home.dart';
import '../onboarding/onboarding_api.dart';
import '../look.dart';
import '../manager/needs_controller.dart';
import '../manager/needs_item.dart';
import '../manager/needs_reads.dart';
import '../manager/needs_view.dart';
import '../me/details_holder.dart';
import '../me/me_page.dart';
import '../me/my_details.dart';
import '../me/panels.dart';
import 'account_panel.dart';

/// What Home runs when the page is pulled down: set by the employee's Home.
class HomeRefresh {
  Future<void> Function()? run;
}

/// The signed-in frame, one per set of rights (NH-554): HR gets Home, Search,
/// Batsi and Me; everyone else gets Home and Me, and Help when they are an
/// employee or a manager and the company has opened it. A tab with nothing
/// behind it yet says so. Tabs are chosen and opened by their id, never by
/// their place.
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
    this.batsiApi,
    this.links,
    this.alerts,
    this.httpClient,
  });

  final AuthController auth;
  final SignedInUser user;
  final AppConfig config;
  final LookController look;

  /// The phone alerts (NH-529). Null in tests that do not care about them.
  final AlertsController? alerts;

  /// Only tests set these.
  final OnboardingApi? api;
  final HrDocumentsApi? hrApi;
  final Camera? camera;

  /// Only tests set these.
  final Viewfinder? viewfinder;
  final FileChooser? files;
  final MyDetailsApi? detailsApi;
  final HelpApi? helpApi;
  final BatsiApi? batsiApi;
  final LinkOpener? links;

  /// Only tests set this: the one connection every call of this screen uses.
  final http.Client? httpClient;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with WidgetsBindingObserver
    implements AlertScreens {
  AuthController get auth => widget.auth;
  SignedInUser get user => widget.user;
  AppConfig get config => widget.config;
  LookController get look => widget.look;

  /// The last answer for Me and Bank: one per sign-in, kept here because the
  /// shell throws a tab away on every switch. Emptied on sign-out.
  late final MyDetailsHolder _holder = MyDetailsHolder(
    widget.detailsApi ?? MyDetailsApi(client: _client(config)),
  )..followPause(user.companyPaused);

  /// Every call of this screen begins for the person, company and rights it
  /// was drawn for. If any of them changes first, the call stops before it
  /// leaves the phone (NH-554, A-23).
  ApiClient _client(AppConfig forConfig) => ApiClient(
    config: forConfig,
    tokenProvider: () => auth.idTokenFor(user.identity),
    httpClient: widget.httpClient,
  );

  /// Still the same person, company and rights that this screen was made for.
  bool _stillMine() =>
      mounted &&
      auth.status == AuthStatus.signedIn &&
      auth.user?.identity == user.identity;

  MeScope get _scope =>
      MeScope(auth: auth, holder: _holder, work: widget.alerts?.work);

  final _shell = ShellController();
  final _hrHandle = HrHomeHandle();

  /// The employee's documents: one per sign-in, so the panel that opens from
  /// Home and the one that opens from Me are the same.
  DocumentsFlow? _flowMade;
  DocumentsFlow get _flow => _flowMade ??= DocumentsFlow(
    auth: auth,
    api: widget.api ?? OnboardingApi(client: _client(config)),
    camera: widget.camera ?? PhoneCamera(),
    viewfinder: widget.viewfinder,
    files: widget.files,
    paused: user.companyPaused,
    work: widget.alerts?.work,
  );

  /// The company's name, for the line under HR's name on Me. Null until read;
  /// a failed read is tried again the next time Me is drawn.
  final _company = ValueNotifier<String?>(null);
  bool _readingCompany = false;

  Future<void> _readCompany() async {
    if (_readingCompany || _company.value != null) return;
    _readingCompany = true;
    try {
      final body = await _client(config).getJson('/v1/company');
      final name = body['name'];
      if (_stillMine() && name is String && name.isNotEmpty) {
        _company.value = name;
      }
    } catch (_) {
      // The email stays under the name.
    } finally {
      _readingCompany = false;
    }
  }

  /// What pulling down Home runs; one per sign-in, never shared with the next.
  final _refresh = HomeRefresh();

  /// HR's document client, made once and not on every redraw.
  late final HrDocumentsApi? _hrDocuments = config.documentApiBaseUrl.isEmpty
      ? null
      : HrDocumentsApi(
          client: _client(config.forDocuments),
          pdf: PhonePdfPreview.forThisPhone(),
        );

  /// The list on a manager's, an admin's or an approver's Home.
  late final NeedsController? _needs = user.rights.hasNeedsList
      ? NeedsController(
          reads: NeedsReads(
            main: _client(config),
            recruitment: config.hasRecruitmentAddress
                ? _client(config.forRecruitment)
                : null,
          ),
          rights: user.rights,
          stillMine: _stillMine,
        )
      : null;

  /// HR's chat with Batsi: one per sign-in, and only when the build has
  /// Batsi's address (NH-547). Without it the Batsi tab is the older "coming
  /// soon" and nothing is called.
  late final BatsiHolder? _batsi = user.rights.isHr && config.hasBatsiAddress
      ? BatsiHolder(
          api:
              widget.batsiApi ??
              HttpBatsiApi(
                main: _client(config),
                batsi: _client(config.forBatsi),
                renewToken: () => auth.renewedIdTokenFor(user.identity),
              ),
          auth: auth,
          isRecruiter: user.rights.isRecruiter,
        )
      : null;

  @override
  void initState() {
    super.initState();
    _batsi?.refresh();
    auth.addListener(_authChanged);
    widget.alerts?.attach(this);
    WidgetsBinding.instance.addObserver(this);
  }

  // ------------------------------------------------- what an alert can open

  @override
  void goHome() {
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    _shell.open('home');
  }

  @override
  bool isAlreadyOpen(AlertOpens what, String id) =>
      what == AlertOpens.idToCheck && (_hrHandle.isOpen?.call(id) ?? false);

  @override
  Future<void> open(AlertOpens what, String id) async {
    // The Home tab may have just been chosen: let it draw first.
    await SchedulerBinding.instance.endOfFrame;
    if (!mounted) return;
    switch (what) {
      case AlertOpens.idToCheck:
        // Not awaited: the panel stays open until HR closes it, and a second
        // alert must be taken meanwhile. The screen ends the tap's pass itself.
        final openById = _hrHandle.openById;
        if (openById == null) {
          auth.clearPass();
        } else {
          unawaited(openById(id));
        }
      case AlertOpens.idPhoto:
        // The id is not compared: the server's list gives none. What counts is
        // that this person's ID is sent back now.
        final mine = await _flow.readNow();
        if (!mounted || mine == null) return;
        if (mine.id == IdState.sentBack && !_flow.paused) {
          // On the tap's own answer, not on whatever a refresh left behind.
          unawaited(_flow.takePhoto(context, from: mine));
        }
      case AlertOpens.documentsPanel:
        final mine = await _flow.readNow();
        if (!mounted || mine == null) return;
        unawaited(_flow.openPanel(context));
    }
  }

  @override
  void stayClosed() {
    if (mounted) showAppToast(context, hrWords.stayClosed, done: false);
  }

  @override
  void refreshHome() {
    if (!mounted) return;
    if (user.rights.isHr) {
      _hrHandle.reload?.call();
    } else if (user.rights.isEmployee && !_flow.isOpening) {
      _flow.load();
    }
  }

  /// First time the person has something with HR: the iPhone's own question,
  /// if nothing is open on top (NH-529, section 3).
  /// False when something is open on top: the caller tries again later.
  bool _askAboutAlerts() {
    if (!mounted) return true;
    if (ModalRoute.of(context)?.isCurrent != true) return false;
    unawaited(widget.alerts?.askOnce());
    return true;
  }

  /// Signed out, or another person, company or set of rights: nothing kept
  /// stays, at once, not when the screen is thrown away a moment later
  /// (NH-554, A-19). A pause alone is not a change.
  void _authChanged() {
    if (auth.status != AuthStatus.signedIn ||
        auth.user?.identity != user.identity) {
      _dropKept();
      return;
    }
    // Same person, company and rights: a pause that changed is used at once.
    final paused = auth.user!.companyPaused;
    _holder.followPause(paused);
    _flowMade?.followPause(paused);
  }

  void _dropKept() {
    _holder.clear();
    _flowMade?.forget();
    _needs?.forget();
    _batsi?.forget();
    _company.value = null;
  }

  /// The app is back in front: the waiting list is read again (A-17).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _stillMine()) _needs?.load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.alerts?.detach(this);
    auth.removeListener(_authChanged);
    _holder.dispose();
    _flowMade?.dispose();
    _needs?.dispose();
    _batsi?.dispose();
    _company.dispose();
    super.dispose();
  }

  /// A button on the waiting list. The screens behind them are other cards
  /// (NH-544, NH-546, NH-549): until one is built, today's words.
  void _openNeed(NeedItem item) =>
      showAppToast(context, comingSoon, done: false);

  @override
  Widget build(BuildContext context) {
    final rights = user.rights;
    final hr = rights.isHr;
    final refresh = _refresh;
    void account() {
      unawaited(_readCompany());
      showAppSheet<void>(
        context,
        builder: (_) => AccountPanel(
          auth: auth,
          user: user,
          look: look,
          alerts: widget.alerts,
          company: _company,
        ),
      );
    }

    // The round initials button belongs to an employee's pages only.
    final initials = !hr && rights.isEmployee ? user.initials : null;
    AppPage page({
      String? title,
      bool mark = false,
      required List<Widget> children,
      Future<void> Function()? onRefresh,
    }) => AppPage(
      onRefresh: onRefresh,
      title: title,
      mark: mark,
      initials: initials,
      accountLabel: appWords.account,
      onAccount: account,
      children: children,
    );
    final greeting = user.firstName.isEmpty
        ? appWords.home
        : '${appWords.hi} ${user.firstName}';
    final me = ShellTab(
      id: _meId,
      tab: AppTab(label: appWords.me, icon: AppIcons.user),
      builder: (context, _) => page(
        children: [
          if (hr) ...[
            Builder(
              builder: (context) {
                unawaited(_readCompany());
                return ValueListenableBuilder(
                  valueListenable: _company,
                  builder: (context, company, _) => _Who(
                    user,
                    line: company == null ? null : '${appWords.hr} · $company',
                  ),
                );
              },
            ),
            LookAndSignOut(auth: auth, look: look, alerts: widget.alerts),
          ] else if (rights.isEmployee)
            MePage(auth: auth, user: user, holder: _holder, documents: _flow)
          else ...[
            // A manager or an admin with no employee record: who they are,
            // the look, Sign out. No details, pay, bank or alerts test.
            _Who(user),
            LookAndSignOut(auth: auth, look: look),
          ],
        ],
      ),
    );
    if (hr) {
      final batsi = _batsi;
      Widget shell() => AppShell(
        controller: _shell,
        tabs: [
          ShellTab(
            id: _homeId,
            tab: AppTab(label: appWords.home, icon: AppIcons.house),
            builder: (_, _) => HrHome(
              // A new person starts afresh.
              key: ValueKey(user.identity),
              auth: auth,
              work: widget.alerts?.work,
              handle: _hrHandle,
              onFirstList: () => _askAboutAlerts(),
              api: widget.hrApi ?? _hrDocuments,
              page: (title, children) =>
                  page(title: title, mark: true, children: children),
            ),
          ),
          ShellTab(
            id: 'search',
            tab: AppTab(label: appWords.search, icon: AppIcons.search),
            builder: (_, _) =>
                page(title: appWords.search, children: const [_NotYet()]),
          ),
          // With Batsi's address: the tab is there only while the company has
          // Ask Batsi on, and opens a full screen of its own. Without it:
          // "This is coming soon." as before.
          if (batsi == null || batsi.showTab)
            ShellTab(
              id: 'batsi',
              tab: AppTab(label: appWords.batsi, icon: AppIcons.sparkles),
              onSelect: batsi == null
                  ? null
                  : () {
                      unawaited(_readCompany());
                      openBatsi(
                        context,
                        holder: batsi,
                        firstName: user.firstName,
                        fullName: user.fullName,
                        initials: user.initials,
                        company: _company,
                      );
                    },
              builder: (_, _) =>
                  page(title: appWords.batsi, children: const [_NotYet()]),
            ),
          me,
        ],
      );
      return batsi == null
          ? shell()
          : ListenableBuilder(
              listenable: batsi,
              builder: (context, _) => shell(),
            );
    }
    final links = widget.links ?? const PhoneLinks();
    final needs = _needs;
    // Only someone an employee or a manager may ask HR; an admin alone makes
    // no help call at all (R-4).
    final wantsHelp = rights.isEmployee || rights.isManager;
    // An admin with nothing else: the one line "Company settings are on the
    // web." under "Nothing needs you".
    final adminOnly =
        rights.isAdmin &&
        !rights.isEmployee &&
        !rights.isManager &&
        !rights.canApproveOffers;

    Widget frame(HelpStore? help) {
      // Help is there unless the company has said it is closed.
      final helpOpen = help != null && help.open != false;
      return AppShell(
        controller: _shell,
        tabs: [
          ShellTab(
            id: _homeId,
            tab: AppTab(label: appWords.home, icon: AppIcons.house),
            builder: (context, open) {
              if (!rights.isEmployee) {
                // No employee Home: the waiting list is the whole Home.
                return NeedsView(
                  // A new person starts afresh.
                  key: ValueKey(('needs', user.identity)),
                  controller: needs!,
                  onItem: _openNeed,
                  adminOnly: adminOnly,
                  page: (title, children) => page(
                    title: title,
                    mark: true,
                    children: children,
                    onRefresh: needs.load,
                  ),
                );
              }
              void ask() => openCompose(
                context,
                store: help!,
                links: links,
                afterSend: () => open(_helpId),
              );
              return page(
                title: greeting,
                mark: true,
                onRefresh: () async {
                  // Pulling down also asks whether Help is open (at most
                  // once a minute after a "closed"), and reads both parts
                  // of an employee who also has a list.
                  help!.checkOpen();
                  await Future.wait([?refresh.run?.call(), ?needs?.load()]);
                },
                children: [
                  HelpDoor(
                    ask: helpOpen ? ask : null,
                    child: EmployeeHome(
                      // A new person starts afresh.
                      key: ValueKey(user.identity),
                      flow: _flow,
                      openMe: () => open(_meId),
                      openBank: () => showBankPanel(context, _scope),
                      refresh: refresh,
                      onIdWithHr: _askAboutAlerts,
                    ),
                  ),
                  if (needs != null)
                    NeedsSection(
                      key: ValueKey(('needs', user.identity)),
                      controller: needs,
                      onItem: _openNeed,
                      adminOnly: false,
                    ),
                ],
              );
            },
          ),
          me,
          if (helpOpen)
            ShellTab(
              id: _helpId,
              tab: AppTab(label: appWords.help, icon: AppIcons.messageCircle),
              builder: (context, _) => HelpTab(
                store: help,
                links: links,
                page: (children, onRefresh) => page(
                  title: appWords.helpTitle,
                  onRefresh: onRefresh,
                  children: children,
                ),
              ),
            ),
        ],
      );
    }

    if (!wantsHelp) return frame(null);
    return HelpScope(
      // A new person starts afresh.
      key: ValueKey(('help', user.identity)),
      auth: auth,
      api: widget.helpApi ?? HelpApi(client: _client(config)),
      builder: (context, help) => frame(help),
    );
  }
}

const _homeId = 'home';
const _meId = 'me';
const _helpId = 'help';

/// Top of Me: the person, centred.
class _Who extends StatelessWidget {
  const _Who(this.user, {this.line});

  final SignedInUser user;

  /// The line under the name; the email when there is none.
  final String? line;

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
        line ?? user.email,
        textAlign: TextAlign.center,
        style: AppText.body(context)
            .copyWith(fontSize: 16, color: context.colors.subtle),
      ),
    ],
  );
}

class _NotYet extends StatelessWidget {
  const _NotYet();

  @override
  Widget build(BuildContext context) =>
      AppCard(child: Text(comingSoon, style: AppText.body(context)));
}
