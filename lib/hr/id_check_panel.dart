import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import 'dart:math' as math;

import '../auth/auth_controller.dart';
import '../device/pdf_preview.dart';
import '../device/privacy_cover.dart';
import '../onboarding/onboarding_api.dart';
import '../onboarding/signed_out_closes.dart';
import '../onboarding/words.dart';
import 'hr_documents_api.dart';
import 'hr_words.dart';

/// What HR decided, handed back when the panel closes. Null: nothing decided.
enum HrDecision { accepted, askedForNew }

enum _Stage { look, sure, reason }

/// The panel HR sees after Check: the person, the document, what Batsi
/// compared, and the two ways out. The file is only ever in memory and goes
/// when the panel closes; while the app is not the one in use, a cover hides it
/// from the phone's app switcher.
class IdCheckPanel extends StatefulWidget {
  const IdCheckPanel({
    super.key,
    required this.auth,
    required this.api,
    required this.document,
    required this.file,
    required this.comparisons,
    required this.busy,
  });

  final AuthController auth;
  final HrDocumentsApi api;
  final WaitingDocument document;
  final OpenedFile file;
  final List<Comparison> comparisons;

  /// True while a decision is on its way, so the sheet cannot be dragged shut.
  final ValueNotifier<bool> busy;

  @override
  State<IdCheckPanel> createState() => _IdCheckPanelState();
}

class _IdCheckPanelState extends State<IdCheckPanel>
    with SignedOutCloses<IdCheckPanel> {
  @override
  AuthController get auth => widget.auth;

  _Stage _stage = _Stage.look;
  String? _reason;
  String? _problem;
  bool _sending = false;

  /// The picture has really been drawn: only then can HR decide. A PDF and a
  /// picture that will not draw are never decided on the phone.
  bool _drawn = false;
  bool _broken = false;
  MemoryImage? _image;
  ImageStream? _stream;

  /// A PDF drawn page by page, in memory only (NH-566). Nothing is written to
  /// the phone and there is no Share, Save or Open in.
  PdfPages? _pdfPages;
  final _pageImages = <MemoryImage>[];
  bool _closed = false;
  late final ImageStreamListener _listener = ImageStreamListener(
    (_, _) {
      if (mounted) setState(() => _drawn = true);
    },
    onError: (_, _) {
      if (mounted) setState(() => _broken = true);
    },
  );

  /// One request number per decision, kept while the panel is open.
  ({bool accept, String reason})? _keyFor;
  String? _key;

  @override
  void initState() {
    super.initState();
    if (!widget.file.pdf) {
      final image = _image = MemoryImage(widget.file.bytes);
      _stream = image.resolve(ImageConfiguration.empty)..addListener(_listener);
    } else if (widget.api.pdf.available) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _drawPdf());
    }
  }

  /// Draws every page, one after the other. The decision buttons wait until
  /// the last page is on the screen.
  Future<void> _drawPdf() async {
    final wide =
        (MediaQuery.of(context).size.width *
                MediaQuery.of(context).devicePixelRatio)
            .round();
    final pages = await widget.api.pdf.open(widget.file.bytes);
    // The bytes are not needed once Swift holds the document.
    widget.file.forget();
    if (pages == null || _closed) {
      await pages?.close();
      if (mounted) {
        setState(() {
          _broken = true;
        });
      }
      return;
    }
    _pdfPages = pages;
    for (var i = 0; i < pages.count; i++) {
      final png = await pages.page(i, width: math.min(wide, 1600));
      if (_closed) return;
      if (png == null || png.isEmpty) {
        if (mounted) {
          setState(() {
            _broken = true;
          });
        }
        return;
      }
      final image = MemoryImage(png);
      // A page counts as drawn only when the picture really decodes.
      var decoded = true;
      if (!mounted) {
        image.evict();
        return;
      }
      // ignore: use_build_context_synchronously
      await precacheImage(image, context, onError: (_, _) => decoded = false);
      if (_closed) {
        image.evict();
        return;
      }
      if (!decoded) {
        image.evict();
        if (mounted) setState(() => _broken = true);
        return;
      }
      setState(() => _pageImages.add(image));
    }
    if (mounted) {
      setState(() {
        _drawn = true;
      });
    }
  }

  @override
  void dispose() {
    _closed = true;
    _stream?.removeListener(_listener);
    // The picture goes from memory as the panel closes, or on sign-out.
    _image?.evict();
    for (final page in _pageImages) {
      page.evict();
    }
    _pageImages.clear();
    _pdfPages?.close();
    widget.file.forget();
    super.dispose();
  }

  WaitingDocument get _doc => widget.document;

  Future<void> _decide({required bool accept}) async {
    if (_sending) return;
    setState(() {
      _sending = true;
      _problem = null;
    });
    widget.busy.value = true;
    String? problem;
    try {
      final same = (accept: accept, reason: _reason ?? '');
      if (_keyFor != same) {
        _keyFor = same;
        _key = HrDocumentsApi.newKey();
      }
      await widget.api.decide(
        _doc,
        accept: accept,
        reason: same.reason,
        key: _key,
      );
    } on Paused {
      problem = onboardingWords.paused;
    } on Refused catch (e) {
      problem = e.words;
    } catch (_) {
      problem = onboardingWords.offline;
    }
    widget.busy.value = false;
    if (!mounted) return;
    if (problem == null) {
      // Sign-out closes every panel, so close only our own, and only once.
      final route = ModalRoute.of(context);
      if (route != null && route.isActive) {
        Navigator.of(context)
            .pop(accept ? HrDecision.accepted : HrDecision.askedForNew);
      }
      return;
    }
    setState(() {
      _sending = false;
      _problem = problem;
    });
  }

  void _go(_Stage stage) => setState(() {
    _stage = stage;
    _problem = null;
  });

  @override
  Widget build(BuildContext context) => PrivacyCover(
    fill: false,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        ..._head(context),
        if (_stage == _Stage.look) ..._look(context),
        if (_stage == _Stage.sure) ..._sure(context),
        if (_stage == _Stage.reason) ..._pick(context),
        if (_problem != null)
          Semantics(
            liveRegion: true,
            child: Text(
              _problem!,
              key: const Key('hr-problem'),
              style: AppText.body(context).copyWith(color: context.colors.warn),
            ),
          ),
      ],
    ),
  );

  List<Widget> _head(BuildContext context) {
    final String title;
    final String line;
    switch (_stage) {
      case _Stage.look:
        title = _doc.employeeName;
        line = _doc.typeName;
      case _Stage.sure:
        title = hrWords.acceptThis;
        line = hrWords.cannotUndo;
      case _Stage.reason:
        title = hrWords.askForNew;
        line = _doc.employeeName.trim().isEmpty
            ? hrWords.theEmployeeReads
            : '${_doc.firstName} ${hrWords.readsReason}';
    }
    return [
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: AppText.heading(context)),
          ),
          Text(line, style: AppText.small(context)),
        ],
      ),
    ];
  }

  Widget _picture() {
    if (widget.file.pdf) {
      if (!widget.api.pdf.available) {
        return AppCard(
          key: const Key('hr-pdf'),
          child: Text(hrWords.pdfNotShown, style: AppText.body(context)),
        );
      }
      if (_broken) {
        return AppCard(
          key: const Key('hr-pdf-broken'),
          child: Text(hrWords.pdfBroken, style: AppText.body(context)),
        );
      }
      return _pdfView();
    }
    if (_broken) {
      return AppCard(
        key: const Key('hr-broken'),
        child: Text(hrWords.pictureBroken, style: AppText.body(context)),
      );
    }
    return PhotoCard(
      key: const Key('hr-id-photo'),
      image: _image!,
      label: hrWords.idPhoto,
    );
  }

  /// The pages, one under the other, in a box that scrolls so the buttons
  /// below stay in reach. Pictures only: nothing here can be selected, shared
  /// or saved.
  Widget _pdfView() {
    final high = math.min(MediaQuery.of(context).size.height * 0.5, 460.0);
    return SizedBox(
      key: const Key('hr-pdf-pages'),
      height: _pageImages.isEmpty ? 120 : high,
      child: _pageImages.isEmpty
          ? const Center(child: CircularProgressIndicator.adaptive())
          : ListView.separated(
              itemCount: _pageImages.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, i) => Semantics(
                image: true,
                label: '${hrWords.pdfPageOf} ${i + 1}',
                child: Image(
                  key: Key('hr-pdf-page-$i'),
                  image: _pageImages[i],
                  fit: BoxFit.fitWidth,
                  gaplessPlayback: true,
                ),
              ),
            ),
    );
  }

  List<Widget> _look(BuildContext context) => [
    _picture(),
    if (_drawn && widget.comparisons.isNotEmpty)
      CheckList(
        rows: [
          for (final c in widget.comparisons)
            c.unsure
                ? CheckRow.unsure(c.words)
                : CheckRow(c.words, ok: c.agrees),
        ],
      ),
    // No decision on a document HR has not seen.
    if (_drawn)
      ButtonPair(
        second: BigButton(
          key: const Key('hr-ask-new'),
          label: hrWords.askForNew,
          style: BigButtonStyle.quiet,
          onPressed: () => _go(_Stage.reason),
        ),
        main: BigButton(
          key: const Key('hr-accept'),
          label: hrWords.acceptDocument,
          onPressed: () => _go(_Stage.sure),
        ),
      ),
  ];

  List<Widget> _sure(BuildContext context) => [
    ButtonPair(
      second: BigButton(
        key: const Key('hr-cancel'),
        label: hrWords.cancel,
        style: BigButtonStyle.quiet,
        onPressed: _sending ? null : () => _go(_Stage.look),
      ),
      main: BigButton(
        key: const Key('hr-accept-sure'),
        label: hrWords.acceptDocument,
        busy: _sending,
        onPressed: _sending ? null : () => _decide(accept: true),
      ),
    ),
  ];

  List<Widget> _pick(BuildContext context) => [
    ChoicePills(
      choices: hrWords.reasons,
      chosen: _reason,
      onChosen: (r) => setState(() => _reason = r),
    ),
    BigButton(
      key: const Key('hr-send-new'),
      label: hrWords.askForNew,
      busy: _sending,
      // Never without a reason.
      onPressed: _reason == null || _sending
          ? null
          : () => _decide(accept: false),
    ),
  ];
}
