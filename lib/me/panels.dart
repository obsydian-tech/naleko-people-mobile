import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import '../alerts/protected_work.dart';
import '../auth/auth_controller.dart';
import '../device/privacy_cover.dart';
import '../onboarding/onboarding_api.dart';
import '../onboarding/signed_out_closes.dart';
import 'details_holder.dart';
import 'me_words.dart';
import 'my_details.dart';
import 'reveal_controller.dart';

/// Everything a panel needs to know about the signed-in person.
class MeScope {
  const MeScope({required this.auth, required this.holder, this.work});

  final AuthController auth;
  final MyDetailsHolder holder;

  /// What a tapped alert waits for: a details form with changes in it.
  final ProtectedWork? work;
}

Widget _heading(BuildContext context, String text) =>
    Semantics(header: true, child: Text(text, style: AppText.heading(context)));

Widget _problemLine(BuildContext context, String? text, {Key? key}) =>
    text == null
    ? const SizedBox.shrink()
    : Semantics(
        liveRegion: true,
        child: Text(
          text,
          key: key,
          style: AppText.body(context).copyWith(color: context.colors.warn),
        ),
      );

bool _stopped(MeScope scope, MyDetails details) =>
    details.closed ||
    scope.holder.closedFound ||
    scope.holder.pausedFound ||
    (scope.auth.user?.companyPaused ?? false);

/// Opens the Bank panel. Home's Bank tile and Me's Bank row both come here.
Future<void> showBankPanel(BuildContext context, MeScope scope) {
  // Asked every time, so a new "With HR" or new last four digits show; the
  // last answer stays on screen meanwhile.
  scope.holder.refresh();
  return showAppSheet<void>(context, builder: (_) => _BankPanel(scope));
}

Future<void> showIdAndTaxPanel(BuildContext context, MeScope scope) =>
    showAppSheet<void>(context, builder: (_) => _IdTaxPanel(scope));

Future<void> showEmergencyPanel(BuildContext context, MeScope scope) =>
    showAppSheet<void>(context, builder: (_) => _EmergencyPanel(scope));

/// Resolves to true when something was saved.
Future<bool?> showPhoneAndAddressPanel(BuildContext context, MeScope scope) {
  final busy = ValueNotifier(false);
  return showAppSheet<bool>(
    context,
    locked: busy,
    builder: (_) => _PhoneAddressPanel(scope, busy),
  ).whenComplete(busy.dispose);
}

// ---------------------------------------------------------------- shared body

/// Shows the right thing while the answer is not there yet.
class _Answered extends StatefulWidget {
  const _Answered({
    required this.scope,
    required this.title,
    required this.build,
  });

  final MeScope scope;
  final String title;
  final Widget Function(BuildContext, MyPage) build;

  @override
  State<_Answered> createState() => _AnsweredState();
}

class _AnsweredState extends State<_Answered> with SignedOutCloses<_Answered> {
  @override
  AuthController get auth => widget.scope.auth;

  @override
  Widget build(BuildContext context) => PrivacyCover(
    fill: false,
    child: ListenableBuilder(
      listenable: widget.scope.holder,
      builder: (context, _) {
        final h = widget.scope.holder;
        final page = h.page;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            _heading(context, widget.title),
            if (page != null)
              widget.build(context, page)
            else if (h.noRecord != null)
              Text(h.noRecord!, style: AppText.body(context))
            else if (h.failed)
              ..._failed(context, h)
            else
              const Center(child: AppSpinner()),
          ],
        );
      },
    ),
  );

  List<Widget> _failed(BuildContext context, MyDetailsHolder h) => [
    Text(meWords.loadFailed, style: AppText.body(context)),
    BigButton(
      label: meWords.tryAgain,
      style: BigButtonStyle.quiet,
      onPressed: h.refresh,
    ),
  ];
}

class _Reveals extends StatefulWidget {
  const _Reveals({required this.scope, required this.child});

  final MeScope scope;
  final Widget Function(RevealController) child;

  @override
  State<_Reveals> createState() => _RevealsState();
}

class _RevealsState extends State<_Reveals> {
  late final RevealController _reveal = RevealController(
    api: widget.scope.holder.api,
    auth: widget.scope.auth,
    isOpen: () => mounted && (ModalRoute.of(context)?.isActive ?? true),
  );

  @override
  void dispose() {
    _reveal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _reveal,
    builder: (context, _) => widget.child(_reveal),
  );
}

Widget _secret(
  RevealController reveal,
  String field,
  String label,
  Hidden hidden,
  String dots,
) {
  if (!hidden.held) {
    return AppListItem(title: label, subtitle: meWords.missing);
  }
  final last4 = hidden.last4 ?? '';
  final got = reveal.shown[field];
  return SecretRow(
    key: Key('secret-$field'),
    label: label,
    hidden: '$dots $last4'.trim(),
    readOut: last4.isEmpty
        ? 'hidden'
        : 'hidden, last four digits ${last4.split('').join(' ')}',
    showWord: 'Show',
    hideWord: 'Hide',
    shown: got?.value,
    lines: got?.parts ?? const [],
    onTap: () => reveal.toggle(field),
  );
}

Widget _recorded(BuildContext context) => Text(
  meWords.recorded,
  key: const Key('recorded-line'),
  style: AppText.small(context),
);

// ---------------------------------------------------------------- the panels

class _BankPanel extends StatelessWidget {
  const _BankPanel(this.scope);

  final MeScope scope;

  @override
  Widget build(BuildContext context) => _Reveals(
    scope: scope,
    child: (reveal) => _Answered(
      scope: scope,
      title: meWords.bank,
      build: (context, page) {
        final d = page.details;
        final c = context.colors;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            AppList(
              children: [
                _secret(
                  reveal,
                  'bank_account',
                  meWords.account,
                  d.bank,
                  '••••',
                ),
              ],
            ),
            if (d.bank.held) _recorded(context),
            if (reveal.problem != null)
              _problemLine(
                context,
                reveal.problem,
                key: const Key('reveal-problem'),
              ),
            if (page.bankWaiting)
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 10,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: StatusChip(
                        meWords.withHr,
                        icon: AppIcons.clock,
                        color: c.ink,
                      ),
                    ),
                    Text(meWords.payGoesHere, style: AppText.body(context)),
                  ],
                ),
              )
            else if (!_stopped(scope, d))
              BigButton(
                key: const Key('change-account'),
                label: meWords.changeAccount,
                icon: AppIcons.camera,
                onPressed: () => showComingSoon(context, meWords.changeAccount),
              ),
          ],
        );
      },
    ),
  );
}

class _IdTaxPanel extends StatelessWidget {
  const _IdTaxPanel(this.scope);

  final MeScope scope;

  @override
  Widget build(BuildContext context) => _Reveals(
    scope: scope,
    child: (reveal) => _Answered(
      scope: scope,
      title: meWords.idAndTax,
      build: (context, page) {
        final d = page.details;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            AppList(
              children: [
                _secret(
                  reveal,
                  'id_number',
                  meWords.idNumber,
                  d.idNumber,
                  '•••••',
                ),
                _secret(
                  reveal,
                  'tax_number',
                  meWords.taxNumber,
                  d.taxNumber,
                  '•••••',
                ),
              ],
            ),
            if (d.idNumber.held || d.taxNumber.held) _recorded(context),
            if (reveal.problem != null)
              _problemLine(
                context,
                reveal.problem,
                key: const Key('reveal-problem'),
              ),
            if (!_stopped(scope, d))
              BigButton(
                key: const Key('ask-for-change'),
                label: meWords.askForChange,
                style: BigButtonStyle.quiet,
                onPressed: () => showComingSoon(context, meWords.askForChange),
              ),
          ],
        );
      },
    ),
  );
}

class _EmergencyPanel extends StatelessWidget {
  const _EmergencyPanel(this.scope);

  final MeScope scope;

  @override
  Widget build(BuildContext context) => _Answered(
    scope: scope,
    title: meWords.emergencyContact,
    build: (context, page) {
      final contacts = page.details.contacts;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          if (contacts.isEmpty)
            Text(meWords.noContacts, style: AppText.body(context))
          else
            AppList(
              children: [
                for (final c in contacts)
                  AppListItem(
                    icon: AppIcons.phone,
                    title: c.name ?? meWords.missing,
                    subtitle: c.detailLine.isEmpty ? null : c.detailLine,
                    trailing: const SizedBox.shrink(),
                  ),
              ],
            ),
          BigButton(
            label: meWords.done,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      );
    },
  );
}

class _PhoneAddressPanel extends StatefulWidget {
  const _PhoneAddressPanel(this.scope, this.busy);

  final MeScope scope;
  final ValueNotifier<bool> busy;

  @override
  State<_PhoneAddressPanel> createState() => _PhoneAddressPanelState();
}

class _PhoneAddressPanelState extends State<_PhoneAddressPanel>
    with SignedOutCloses<_PhoneAddressPanel> {
  @override
  AuthController get auth => widget.scope.auth;

  late int _version;

  /// What the record held when the panel opened (or what it was last told).
  /// "What changed" is worked out from these, never from a refresh behind it.
  late String _openPhone;
  late String _openAddress;
  late final TextEditingController _phone;
  late final TextEditingController _address;
  late bool _closed;
  late bool _paused;
  bool _saving = false;
  Hold? _hold;
  String? _problem;
  String? _phoneError;
  String? _addressError;

  @override
  void initState() {
    super.initState();
    final d = widget.scope.holder.page!.details;
    _version = d.version;
    _openPhone = d.phone ?? '';
    _openAddress = d.address ?? '';
    _phone = TextEditingController(text: _openPhone)..addListener(_syncHold);
    _address = TextEditingController(text: _openAddress)
      ..addListener(_syncHold);
    final h = widget.scope.holder;
    _closed = d.closed || h.closedFound;
    _paused = (widget.scope.auth.user?.companyPaused ?? false) || h.pausedFound;
  }

  @override
  void dispose() {
    _hold?.release();
    _hold = null;
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  /// A field that differs from what was saved, or a save on its way, is not
  /// closed by a tapped alert (NH-529, 5.4).
  void _syncHold() {
    final changed =
        _phone.text.trim() != _openPhone.trim() ||
        _address.text.trim() != _openAddress.trim();
    final need = _saving || changed;
    if (need && _hold == null) {
      _hold = widget.scope.work?.hold();
    } else if (!need && _hold != null) {
      _hold!.release();
      _hold = null;
    }
  }

  bool get _canSave => !_closed && !_paused;

  Future<void> _save() async {
    if (_saving) return;
    final changes = <String, String>{
      if (_phone.text.trim() != _openPhone.trim()) 'phone': _phone.text.trim(),
      if (_address.text.trim() != _openAddress.trim())
        'address': _address.text.trim(),
    };
    if (changes.isEmpty) {
      Navigator.of(context).pop(false);
      return;
    }
    setState(() {
      _saving = true;
      _problem = _phoneError = _addressError = null;
    });
    widget.busy.value = true;
    _syncHold();
    final holder = widget.scope.holder;
    Object? failure;
    MyDetails? saved;
    try {
      saved = await holder.api.save(_version, changes);
    } catch (e) {
      failure = e;
    }
    // What the server said about the person outlives this panel.
    if (failure is RecordClosed) holder.markClosed();
    if (failure is Paused) holder.markPaused();
    if (saved != null) holder.applySaved(saved);
    // Signed out, or the panel gone, while the answer was on its way: nothing
    // here is touched any more.
    if (!mounted) return;
    widget.busy.value = false;
    String? problem;
    switch (failure) {
      case null:
        break;
      case Problems(:final byField):
        _phoneError = byField['phone'];
        _addressError = byField['address'];
        problem = _phoneError == null && _addressError == null
            ? meWords.notSaved
            : null;
      case Changed(:final latest):
        if (latest == null) {
          problem = meWords.notSaved;
        } else if (_holds(latest, changes)) {
          saved = latest;
          holder.applySaved(latest);
        } else {
          _version = latest.version;
          _openPhone = latest.phone ?? '';
          _openAddress = latest.address ?? '';
          _phone.text = _openPhone;
          _address.text = _openAddress;
          holder.applySaved(latest);
          problem = meWords.changedElsewhere;
        }
      case RecordClosed():
        _closed = true;
      case Paused():
        _paused = true;
        problem = meWords.paused;
      default:
        problem = meWords.notSaved;
    }
    if (saved != null) {
      final route = ModalRoute.of(context);
      if (route != null && route.isActive) Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _saving = false;
      _problem = problem;
    });
    _syncHold();
  }

  /// The record already holds what was typed (a lost answer, tried again).
  bool _holds(MyDetails latest, Map<String, String> changes) =>
      (!changes.containsKey('phone') ||
          (latest.phone ?? '') == changes['phone']) &&
      (!changes.containsKey('address') ||
          (latest.address ?? '') == changes['address']);

  @override
  Widget build(BuildContext context) => PrivacyCover(
    fill: false,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        _heading(context, meWords.phoneAndAddress),
        AppField(
          fieldKey: const Key('field-phone'),
          label: meWords.phone,
          controller: _phone,
          enabled: _canSave && !_saving,
          keyboardType: TextInputType.phone,
          error: _phoneError,
        ),
        AppField(
          fieldKey: const Key('field-address'),
          label: meWords.address,
          controller: _address,
          enabled: _canSave && !_saving,
          keyboardType: TextInputType.streetAddress,
          error: _addressError,
        ),
        if (_problem != null)
          _problemLine(context, _problem, key: const Key('save-problem')),
        if (_paused && _problem == null)
          Text(meWords.paused, style: AppText.body(context)),
        if (_canSave)
          BigButton(
            key: const Key('save-details'),
            label: meWords.save,
            busy: _saving,
            onPressed: _saving ? null : _save,
          ),
      ],
    ),
  );
}
