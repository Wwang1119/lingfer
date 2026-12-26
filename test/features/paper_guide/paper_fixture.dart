import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:lingfer/features/importer/domain/parsed_document.dart';
import 'package:lingfer/features/paper_guide/domain/paper_index.dart';

const sampleIssue = 'We examined whether daily reading changed recall.';
const sampleMethod = 'We recruited 42 readers and compared two groups.';
const sampleResult =
    'We found no significant difference (2.75 mg vs. 3.25 mg, p = 0.18).';
const sampleLimit =
    'We cannot establish causality because this was a small sample.';

Future<Book> addPaper(
  AppDatabase db, {
  String id = 'paper',
  int middle = 0,
  List<ParsedChapter>? chapters,
  String edition = 'edition one',
}) async {
  await ImportService(booksDao: db.booksDao).persistParsedDocument(
    bookId: id,
    filePath: '$id.pdf',
    sourceType: 'pdf',
    contentHash: paperDigest(edition),
    parsed: ParsedDocument(
      title: 'Reading and recall',
      author: 'Synthetic sample',
      chapters:
          chapters ??
          [
            const ParsedChapter(
              title: 'Abstract',
              paragraphs: [sampleIssue],
              sourcePdfPages: [0],
            ),
            const ParsedChapter(
              title: '1 Methods',
              paragraphs: [sampleMethod],
              sourcePdfPages: [1],
            ),
            ParsedChapter(
              title: '2.1 Results',
              paragraphs: [
                for (int i = 0; i < middle; i++) 'Example of ordinary text $i.',
                'Control study. $sampleResult No later sentence applies.',
                'Figure 2. We found marked improvement in duration.',
              ],
              sourcePdfPages: List.filled(middle + 2, 3),
            ),
            const ParsedChapter(
              title: '3 Limitations',
              paragraphs: [sampleLimit],
              sourcePdfPages: [6],
            ),
            const ParsedChapter(
              title: 'References',
              paragraphs: [
                'We found an unrelated association in a cited study.',
              ],
              sourcePdfPages: [7],
            ),
          ],
    ),
  );
  return (await db.booksDao.getBookById(id))!;
}
