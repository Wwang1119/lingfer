import '../db/app_database.dart';
import 'catalog_epub_ids.dart';

/// Exact assets from 2.7.1+44. Never infer editions from user-editable titles.
const previousEditions = {
  '50e028a2ff0bb64ffe4ce5e93cf78a0d3d42605eb43c147758c00ec7bb1cec67': (
    id: 'alice-in-wonderland',
    previous: "Alice's Adventures in Wonderland",
    corrected: 'Alice’s Adventures in Wonderland · 旧版选读',
    partial: true,
  ),
  '42bb7233e89d64826754cc93746ae60c5f7f8353461c13346bd97c088c72ad2e': (
    id: 'sherlock-scandal',
    previous: 'The Adventures of Sherlock Holmes',
    corrected: 'A Scandal in Bohemia · 旧版选读',
    partial: true,
  ),
  'ca8187fe533c6a88622368c4a6d3a1c2bf1e4919f1e409f62a2e0745968052af': (
    id: 'gift-of-the-magi',
    previous: 'The Gift of the Magi & Other Stories',
    corrected: 'The Gift of the Magi',
    partial: false,
  ),
};

bool isCuratedCatalogBook(Book book) =>
    book.sourceType == 'catalog' ||
    (book.sourceType == 'epub' &&
        (catalogEpubIds.containsKey(book.contentHash) ||
            previousEditions.containsKey(book.contentHash)));
