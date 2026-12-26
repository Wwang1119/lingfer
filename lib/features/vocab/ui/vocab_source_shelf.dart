import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../shared/widgets/widgets.dart';
import '../../library/data/books_stream.dart';

/// Reading a local copy must not require a second import from the system picker.
class VocabSourceShelf extends ConsumerStatefulWidget {
  const VocabSourceShelf({super.key});
  @override
  ConsumerState<VocabSourceShelf> createState() => _SourceShelfState();
}

class _SourceShelfState extends ConsumerState<VocabSourceShelf> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final state = ref.watch(booksStreamProvider);
    final books = state.asData?.value ?? const <Book>[];
    final pattern = _search.text.trim().toLowerCase();
    final matches = pattern.isEmpty
        ? books
        : books
              .where(
                (book) =>
                    book.title.toLowerCase().contains(pattern) ||
                    book.author.toLowerCase().contains(pattern),
              )
              .toList();
    return LingferBottomSheetShell(
      title: LingferVocabStrings.inShelf,
      maxHeightFactor: .86,
      child: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverToBoxAdapter(child: _searchBar(palette)),
          if (state.hasError)
            SliverToBoxAdapter(
              child: LingferSecondaryButton(
                label: LingferStrings.retry,
                onPressed: () => ref.invalidate(booksStreamProvider),
              ),
            )
          else if (state.isLoading && matches.isEmpty)
            const SliverToBoxAdapter(
              child: Center(child: CupertinoActivityIndicator()),
            )
          else if (matches.isEmpty)
            SliverToBoxAdapter(
              child: Text(
                books.isEmpty
                    ? LingferVocabStrings.noBooks
                    : LingferVocabStrings.noResults,
                style: TextStyle(
                  color: palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeBody,
                ),
              ),
            )
          else
            SliverList.builder(
              itemCount: matches.length,
              itemBuilder: (context, i) => _entry(matches[i], palette),
            ),
        ],
      ),
    );
  }

  Widget _searchBar(LingferPalette p) => Row(
    children: [
      Expanded(
        child: CupertinoSearchTextField(
          key: const Key('source_shelf_search'),
          controller: _search,
          placeholder: LingferVocabStrings.filterBooks,
          backgroundColor: p.surface,
          itemColor: p.inkSecondary,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          style: TextStyle(
            color: p.ink,
            fontSize: 16,
            fontFamily: LingferTokens.glossFontFamily,
            fontFamilyFallback: LingferTokens.mixedTextFallback,
          ),
          placeholderStyle: TextStyle(
            color: p.inkSecondary,
            fontSize: 16,
            fontFamily: LingferTokens.glossFontFamily,
            fontFamilyFallback: LingferTokens.mixedTextFallback,
          ),
          onChanged: (_) => setState(() {}),
          onSuffixTap: () => setState(_search.clear),
          onSubmitted: (_) => FocusScope.of(context).unfocus(),
        ),
      ),
      CupertinoButton(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.all(8),
        onPressed: () => Navigator.pop(context),
        child: Text(
          LingferStrings.cancel,
          style: TextStyle(
            color: p.brand,
            fontSize: LingferTokens.fontSizeCaption,
          ),
        ),
      ),
    ],
  );

  Widget _entry(Book book, LingferPalette palette) => CupertinoButton(
    key: ValueKey('source_book_${book.id}'),
    minimumSize: const Size(48, 48),
    onPressed: () => Navigator.of(context).pop(book.id),
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Row(
      children: [
        Icon(CupertinoIcons.book, color: palette.brand, size: 22),
        const SizedBox(width: LingferTokens.space12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                book.title,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: palette.ink,
                  fontSize: LingferTokens.fontSizeBody,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                [
                  book.author.trim(),
                  book.sourceType.toUpperCase(),
                ].where((s) => s.isNotEmpty).join(' · '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeCaption,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Icon(
          CupertinoIcons.chevron_right,
          color: palette.inkSecondary,
          size: 16,
        ),
      ],
    ),
  );
}
