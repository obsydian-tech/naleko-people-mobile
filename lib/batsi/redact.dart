/// The server's number rule, copied from lambda/shared/pii-redact.mjs, so the
/// phone can tell whether a saved question is the one it asked (NH-547, 4.6).
/// Any run of six or more digits, with up to three marks that are neither a
/// letter nor a digit between two digits, and passport-like codes.
final _numberRun = RegExp(
  r'(?<!\p{Nd})\+?\p{Nd}(?:[^\p{L}\p{Nd}]{0,3}\p{Nd}){5,}(?!\p{Nd})',
  unicode: true,
);
final _passportLike = RegExp(r'\b[A-Z]{1,2}\d{6,9}\b');

const _replacement = '[removed]';

String redactNumbers(String text) => text
    .replaceAll(_numberRun, _replacement)
    .replaceAll(_passportLike, _replacement);

/// What the server keeps as a chat's title for a first question
/// (`titleOf`): numbers hidden, runs of spaces joined, at most 80 characters.
String chatTitleOf(String question) {
  final clean = redactNumbers(question).replaceAll(RegExp(r'\s+'), ' ').trim();
  const max = 80;
  // The server counts in UTF-16 units, as Dart does.
  if (clean.length <= max) return clean;
  return '${clean.substring(0, max - 1).trimRight()}…';
}

/// What the server keeps as a message's text: numbers hidden, at most 20,000
/// characters (`textOf`).
String storedTextOf(String text) {
  final clean = redactNumbers(text);
  return clean.length <= 20000 ? clean : clean.substring(0, 20000);
}
