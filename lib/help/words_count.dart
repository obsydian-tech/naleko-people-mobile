/// Counts the way the server does: whole characters, so a picture sign is one
/// (Dart's `length` counts UTF-16 units and can cut one in half).
int characters(String text) => text.runes.length;

/// The first [max] whole characters.
String firstCharacters(String text, int max) => text.runes.length <= max
    ? text
    : String.fromCharCodes(text.runes.take(max));
