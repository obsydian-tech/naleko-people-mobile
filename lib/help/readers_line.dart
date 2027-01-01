import 'help_api.dart';
import 'help_words.dart';

/// Who will read it, in the web's words: the HR team and/or named people.
List<String> readersLines(Readers readers) => [
  if (readers.hr) helpWords.everyoneReads,
  for (final name in readers.names) namedReads(name),
];
