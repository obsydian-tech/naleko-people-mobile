import 'package:url_launcher/url_launcher.dart';

/// Opens an address in the phone's own browser, dialler or mail app. Tests use
/// a stand-in that only remembers what it was asked.
abstract class LinkOpener {
  /// True when the phone took it.
  Future<bool> open(Uri address);
}

class PhoneLinks implements LinkOpener {
  const PhoneLinks();

  @override
  Future<bool> open(Uri address) async {
    try {
      return await launchUrl(address, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}

/// Only `https` addresses are ever opened from the company's words.
Uri? httpsOnly(String address) {
  final uri = Uri.tryParse(address.trim());
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
  return uri;
}
