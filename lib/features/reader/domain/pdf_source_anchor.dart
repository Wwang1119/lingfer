import '../../../core/db/app_database.dart';

final _softWrap = RegExp(r'[-\u00ad]\s*\n\s*');
final _separators = RegExp(r'''[\s.,?!:;"“”‘’()\[\]\-–—]+''');

String _fold(String text) => text
    .replaceAll(_softWrap, '')
    .replaceAll(_separators, ' ')
    .trim()
    .toLowerCase();

/// A single physical page may contain unrelated paragraphs and multiple
/// meanings of one word. Never save a proportional page estimate as evidence.
Paragraph? resolvePdfSource({
  required int page,
  required String sentence,
  required Iterable<Paragraph> candidates,
}) {
  final needle = _fold(sentence);
  if (needle.isEmpty) return null;
  Paragraph? result;
  for (final p in candidates) {
    if (p.sourcePdfPage != null && p.sourcePdfPage != page) continue;
    if (!' ${_fold(p.content)} '.contains(' $needle ')) continue;
    if (result != null) return null;
    result = p;
  }
  return result;
}
