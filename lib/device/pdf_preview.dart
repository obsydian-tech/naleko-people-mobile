import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Draws a PDF as pictures, in memory, so HR can look at it without the phone
/// ever holding the file (NH-566). There is no file, no Share, no Save and no
/// "Open in": the phone's own PDF viewer is never used. What cannot be
/// prevented: a screenshot or a photo of the screen.
abstract class PdfPreview {
  /// True when this phone can draw a PDF inside the app.
  bool get available;

  /// Opens [bytes]. Null when it cannot be drawn (locked with a password,
  /// broken, too big, nothing on it). One document at a time: a new [open]
  /// lets go of the one before.
  Future<PdfPages?> open(Uint8List bytes);
}

/// One opened PDF. [close] lets go of it; call it when the panel closes.
abstract class PdfPages {
  /// How many pages there are (never more than [PdfLimits.mostPages]).
  int get count;

  /// One page as a picture [width] pixels wide. Null when it cannot be drawn.
  Future<Uint8List?> page(int index, {required int width});

  Future<void> close();
}

/// The most pages shown, and the biggest file drawn. An ID, a bank letter or a
/// certificate is a page or two.
class PdfLimits {
  static const mostPages = 20;
  static const mostBytes = 20 * 1024 * 1024;
  static const widestPixels = 1600;
}

/// No preview: the web build, Android, and tests that do not ask for one.
class NoPdfPreview implements PdfPreview {
  const NoPdfPreview();

  @override
  bool get available => false;

  @override
  Future<PdfPages?> open(Uint8List bytes) async => null;
}

/// iPhone: Apple's own PDF engine (PDFKit) in Swift, in memory. Swift only
/// draws what Dart asks for; it writes no file.
class PhonePdfPreview implements PdfPreview {
  const PhonePdfPreview();

  static const channel = MethodChannel('com.naleko.peopleMobile/pdf');

  /// Every opened document has its own number, so a late page or a late close
  /// for an old document can never touch a newer one.
  static int _last = 0;

  /// The iPhone build only.
  static PdfPreview forThisPhone() =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
      ? const PhonePdfPreview()
      : const NoPdfPreview();

  @override
  bool get available => true;

  @override
  Future<PdfPages?> open(Uint8List bytes) async {
    if (bytes.isEmpty || bytes.length > PdfLimits.mostBytes) return null;
    final id = ++_last;
    try {
      final count = await channel.invokeMethod<int>('open', {
        'id': id,
        'bytes': bytes,
      });
      if (count == null || count < 1) return null;
      // Too many pages is refused, never cut: HR must not decide on a
      // document of which only the start was shown.
      if (count > PdfLimits.mostPages) {
        await _Pages(id, count).close();
        return null;
      }
      return _Pages(id, count);
    } catch (_) {
      return null;
    }
  }
}

class _Pages implements PdfPages {
  _Pages(this.id, this.count);

  final int id;

  @override
  final int count;

  @override
  Future<Uint8List?> page(int index, {required int width}) async {
    try {
      return await PhonePdfPreview.channel.invokeMethod<Uint8List>('page', {
        'id': id,
        'index': index,
        'width': width.clamp(200, PdfLimits.widestPixels),
      });
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> close() async {
    try {
      await PhonePdfPreview.channel.invokeMethod<void>('close', {'id': id});
    } catch (_) {}
  }
}
