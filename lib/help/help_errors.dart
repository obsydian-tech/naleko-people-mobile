import '../api/api_client.dart';
import 'help_api.dart';
import 'help_words.dart';

/// What a failed help desk call means for the person.
enum Failure { offline, notSent, changed, used, paused, noRecord, closed, gone }

Failure classify(Object e) {
  if (e is ApiException) {
    final said = e.words;
    switch (e.statusCode) {
      case 409:
        if (said == 'REQUEST_USED') return Failure.used;
        if (said == 'FORM_CHANGED' || said == 'STALE_VERSION') {
          return Failure.changed;
        }
        return Failure.notSent;
      case 403:
        if (said == 'Company paused') return Failure.paused;
        if (said == 'NO_RECORD') return Failure.noRecord;
        return Failure.closed;
      case 404:
        return Failure.gone;
      default:
        return Failure.notSent;
    }
  }
  if (e is BadAnswer) return Failure.notSent;
  return Failure.offline;
}

/// The line under a send that did not go. Null for the ones the screen
/// handles itself (`closed` asks again whether Help is open; `gone` leaves).
String? failureWords(Failure f) => switch (f) {
  Failure.offline => helpWords.noConnection,
  Failure.notSent || Failure.used => helpWords.notSent,
  Failure.changed => helpWords.changed,
  Failure.paused => helpWords.paused,
  Failure.noRecord => helpWords.noRecord,
  Failure.closed || Failure.gone => null,
};
