import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import '../alerts/protected_work.dart';
import '../auth/auth_controller.dart';
import '../device/camera.dart';
import '../device/files.dart';
import '../device/viewfinder.dart';
import '../screens/camera_screen.dart';
import 'consent_screen.dart';
import 'documents_panel.dart';
import 'id_check_screen.dart';
import 'onboarding_api.dart';
import 'words.dart';

/// A sent document the server does not list yet, per signed-in person and
/// document: the number of files it listed before. Kept outside the screens,
/// which are rebuilt when the person changes tabs. As on the web, it shows as
/// With HR at once, so nobody is asked to send it twice.
final _justSent = Expando<Map<String, int>>();

/// Which document the Home card opens for [mine], or null when nothing is owed.
/// A sent-back ID first and alone, else the first owed in the server's order.
String? nextOwed(MyOnboarding mine) {
  if (mine.id == IdState.sentBack) return idType;
  final owed = mine.owed;
  return owed.isEmpty ? null : owed.first.type;
}

/// The new starter's documents, in one place for the whole signed-in frame:
/// what Home draws, what the Documents panel draws (it opens from Home and
/// from Me), and the sending of any one document. One per sign-in, so a panel opened on
/// either tab shows the same answer and follows every refresh.
class DocumentsFlow extends ChangeNotifier with WidgetsBindingObserver {
  DocumentsFlow({
    required this.auth,
    required this.api,
    required this.camera,
    this.viewfinder,
    this.files,
    this.paused = false,
    this.work,
  }) : _tokenPaused = paused {
    WidgetsBinding.instance.addObserver(this);
  }

  final AuthController auth;
  final OnboardingApi api;
  final Camera camera;

  /// Only tests set these: the live camera and the phone's Files.
  final Viewfinder? viewfinder;
  final FileChooser? files;

  /// What an alert tap must wait for: the whole "Take photo" flow.
  final ProtectedWork? work;

  MyOnboarding? mine;
  Exception? failed;
  bool loading = true;

  /// The token says the company is paused, or a server answer did.
  bool paused;

  /// What the sign-in said last about a pause.
  bool _tokenPaused;

  /// A renewal brought a pause value (NH-554, A-19). It is used at once when
  /// it CHANGED from what the sign-in said before; a renewal that says the
  /// same again never undoes a pause a server answer told us about.
  void followPause(bool tokenPaused) {
    if (tokenPaused == _tokenPaused) return;
    _tokenPaused = tokenPaused;
    paused = tokenPaused;
    if (!_dead) notifyListeners();
  }

  /// A bank change the person sent is still with HR.
  bool bankChange = false;

  bool _opening = false;
  bool _dead = false;
  int _asked = 0;

  @override
  void dispose() {
    _dead = true;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Back in the app: HR may have decided since.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_opening && mine != null) {
      load();
    }
  }

  /// The person, the company or a right changed: nothing kept stays, at once.
  void forget() {
    _asked++;
    mine = null;
    failed = null;
    // The screen is still up for a moment: it shows "loading", not a hole.
    loading = true;
    bankChange = false;
    _sent.clear();
    if (!_dead) notifyListeners();
  }

  Map<String, int> get _sent => _justSent[auth] ??= {};

  /// The person and the company together: a kept "just sent" never crosses
  /// to another company or another set of rights (NH-554, A-19).
  String get _person => auth.user?.identity ?? '';

  Future<void> load() async {
    final ask = ++_asked;
    loading = mine == null;
    failed = null;
    notifyListeners();
    MyOnboarding? answer;
    Exception? error;
    try {
      answer = await api.load();
    } on Exception catch (e) {
      error = e;
    } catch (_) {
      // An answer the app cannot read.
      error = const NotReached();
    }
    if (_dead || ask != _asked) return;
    loading = false;
    if (answer != null) mine = _withSent(answer);
    // A refresh with no answer keeps what was on screen.
    failed = mine == null ? error : null;
    notifyListeners();
    if (answer != null) _askBankChange(ask);
  }

  /// The bank change row comes when it comes; Home never waits for it.
  Future<void> _askBankChange(int ask) async {
    final waiting = await api.bankChangeWaiting();
    if (_dead || ask != _asked || waiting == bankChange) return;
    bankChange = waiting;
    notifyListeners();
  }

  String _key(String type) => '$_person|$type';

  /// The server's answer, with a just sent document shown as with HR until the
  /// server lists it.
  MyOnboarding _withSent(MyOnboarding answer) {
    var shown = answer;
    for (final d in answer.documents) {
      final before = _sent[_key(d.type)];
      if (before == null) continue;
      if (d.files > before) {
        _sent.remove(_key(d.type));
      } else {
        shown = shown.withHr(d.type);
      }
    }
    return shown;
  }

  void nowPaused() {
    if (_dead) return;
    paused = true;
    notifyListeners();
  }

  /// The tap's own read (NH-529): a fresh answer, or null when it failed. The
  /// screen takes the same answer. Not the ordinary refresh, which keeps old
  /// data when a read fails and drops the first of two reads.
  Future<MyOnboarding?> readNow() async {
    final ask = ++_asked;
    MyOnboarding? answer;
    Exception? error;
    try {
      answer = await api.load();
    } on Paused {
      nowPaused();
      loading = false;
      // With nothing loaded yet Home still has something to say: the paused
      // line (review L-1 of NH-529).
      if (mine == null) failed = const Paused();
      notifyListeners();
      return null;
    } on Exception catch (e) {
      error = e;
    } catch (_) {
      error = const NotReached();
    }
    if (_dead) return null;
    if (answer != null) {
      // Kept even when an ordinary refresh began after this read: the tap
      // opens on its own answer, and a later refresh simply replaces it.
      final fresh = _withSent(answer);
      loading = false;
      mine = fresh;
      failed = null;
      notifyListeners();
      return fresh;
    }
    // A failed read ends the spinner with the usual message, as the first load
    // would have; a screen that already has an answer keeps it.
    if (ask == _asked || mine == null) {
      loading = false;
      failed = mine == null ? error : null;
      notifyListeners();
    }
    return null;
  }

  /// HR's reason, while [type] is sent back: shown on the camera, including
  /// from "Retake".
  String? _reason(String type) {
    final d = mine?.of(type);
    return d != null && d.state == DocState.sentBack ? d.reason : null;
  }

  /// Something here is open that a tapped alert must not close.
  bool get isOpening => _opening;

  Future<ChosenFile?> _camera(BuildContext context, String type) => openCamera(
    context,
    title: documentTitle(type),
    reason: _reason(type),
    page: isPage(type),
    viewfinder: viewfinder ?? PhoneViewfinder(files: camera),
    photos: camera,
    files: files ?? PhoneFiles(),
  );

  Future<T?> _push<T>(BuildContext context, Widget screen) => Navigator.of(
    context,
    rootNavigator: true,
  ).push<T>(MaterialPageRoute(builder: (_) => screen));

  bool _reading = false;

  /// The Home card's read at the tap is running: the button shows it.
  bool get reading => _reading;

  /// The Home card's button: a fresh read first, because HR or the web may
  /// have changed what is owed, then the journey that read points to. A sent
  /// back ID always goes first and alone. The run of several documents is a
  /// later card (NH-541 part 2): for now the first one owed opens by itself,
  /// and Home asks for the next when it is back.
  Future<void> openOwed(BuildContext context) async {
    if (_reading || _opening) return;
    _reading = true;
    notifyListeners();
    final MyOnboarding? fresh;
    try {
      fresh = await readNow();
    } finally {
      _reading = false;
      if (!_dead) notifyListeners();
    }
    if (_dead || !context.mounted) return;
    if (fresh == null) {
      if (!paused) showAppToast(context, onboardingWords.offline);
      return;
    }
    if (paused) return;
    final type = nextOwed(fresh);
    if (type == null) return;
    await takePhoto(context, from: fresh, type: type);
  }

  /// "Take photo": the privacy notice if it is still to be accepted, the
  /// camera, then the check and the sending. [context] is the screen it was
  /// started from; if that screen is gone by the time a step ends, the flow
  /// stops there. [type] is the document; the ID unless another is given.
  Future<void> takePhoto(
    BuildContext context, {
    MyOnboarding? from,
    String type = idType,
  }) async {
    final start = from ?? mine;
    if (_opening || start == null) return;
    _opening = true;
    final hold = work?.hold();
    try {
      if (!start.consented) {
        final accepted = await _push<bool>(
          context,
          ConsentScreen(
            auth: auth,
            api: api,
            notice: start.notice,
            onPaused: nowPaused,
          ),
        );
        if (_dead || !context.mounted) return;
        if (accepted != true) {
          await load();
          return;
        }
      }
      final first = await _camera(context, type);
      if (first == null || _dead || !context.mounted) {
        if (!_dead) await load();
        return;
      }
      final before = start.of(type)?.files ?? 0;
      final sent = _sent;
      final key = _key(type);
      await _push<void>(
        context,
        IdCheckScreen(
          auth: auth,
          api: api,
          first: first,
          type: type,
          takeAnother: () => _camera(context, type),
          onPaused: nowPaused,
          // Also when the screen was closed while the photo was still going.
          onSent: () {
            sent[key] = before;
            if (!_dead) load();
          },
        ),
      );
      if (!_dead) await load();
    } finally {
      _opening = false;
      hold?.release();
    }
  }

  /// The Documents panel. Any of the four can be photographed from here. It
  /// follows every reload, so what HR decided while it was open shows, and a
  /// document already with HR cannot be sent again. While the company is
  /// paused nothing can be sent.
  Future<void> openPanel(BuildContext context) {
    if (mine == null && !loading) load();
    return showAppSheet<void>(
      context,
      builder: (sheet) => ListenableBuilder(
        listenable: this,
        builder: (sheet, _) => DocumentsPanel(
          documents: mine?.documents,
          loading: loading && mine == null,
          canAdd: !paused,
          onRetry: () {
            Navigator.of(sheet).pop();
            load();
          },
          onAdd: (sheetContext, d) {
            Navigator.of(sheetContext).pop();
            takePhoto(context, type: d.type);
          },
        ),
      ),
    );
  }
}
