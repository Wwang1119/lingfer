import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../shared/widgets/widgets.dart';

enum BookshelfFilter {
  all,
  imported,
  catalog,
}

enum BookshelfSort {
  recentRead,
  recentAdded,
  titleAz,
}

const Set<String> _curatedKnownTitles = <String>{
  'the gift of the magi',
  'the gift of the magi & other stories',
  "alice's adventures in wonderland",
  'the adventures of sherlock holmes',
  'the happy prince and other tales',
  'peter and wendy',
  'the wonderful wizard of oz',
  'around the world in eighty days',
  'the strange case of dr. jekyll and mr. hyde',
  'the time machine',
  'pride and prejudice',
  'the great gatsby',
  'frankenstein',
  'the picture of dorian gray',
  'a room with a view',
  'the souls of black folk',
  'walden',
  'on liberty',
};

bool isCuratedCatalogBook(Book book) {
  if (book.sourceType == 'catalog') {
    return true;
  }
  if (book.sourceType == 'epub' &&
      _curatedKnownTitles.contains(book.title.trim().toLowerCase())) {
    return true;
  }
  return false;
}

List<Book> filterAndSortBooks({
  required List<Book> books,
  required BookshelfFilter filter,
  required BookshelfSort sort,
}) {
  final filtered = books.where((b) {
    switch (filter) {
      case BookshelfFilter.all:
        return true;
      case BookshelfFilter.catalog:
        return isCuratedCatalogBook(b);
      case BookshelfFilter.imported:
        return !isCuratedCatalogBook(b);
    }
  }).toList();

  filtered.sort((a, b) {
    switch (sort) {
      case BookshelfSort.recentRead:
        final aRead = a.lastOpenedAt ?? a.addedAt;
        final bRead = b.lastOpenedAt ?? b.addedAt;
        return bRead.compareTo(aRead);
      case BookshelfSort.recentAdded:
        return b.addedAt.compareTo(a.addedAt);
      case BookshelfSort.titleAz:
        return a.title.toLowerCase().compareTo(b.title.toLowerCase());
    }
  });
  return filtered;
}

/// Bottom sheet allowing the user to rename a book's title and author/note (`Phase D`).
class RenameBookSheet extends StatefulWidget {
  const RenameBookSheet({
    required this.book,
    required this.onSave,
    super.key,
  });

  final Book book;
  final Future<void> Function(String title, String author) onSave;

  @override
  State<RenameBookSheet> createState() => _RenameBookSheetState();
}

class _RenameBookSheetState extends State<RenameBookSheet> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _authorCtrl;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.book.title);
    _authorCtrl = TextEditingController(text: widget.book.author);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _authorCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final nextTitle = _titleCtrl.text.trim();
    if (nextTitle.isEmpty || _isSaving) {
      return;
    }
    setState(() => _isSaving = true);
    final nextAuthor = _authorCtrl.text.trim().isEmpty
        ? widget.book.author
        : _authorCtrl.text.trim();
    await widget.onSave(nextTitle, nextAuthor);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return LingferBottomSheetShell(
      title: LingferStrings.renameBookTitle,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          CupertinoTextField(
            controller: _titleCtrl,
            placeholder: LingferStrings.bookTitlePlaceholder,
            padding: const EdgeInsets.all(LingferTokens.space12),
            style: TextStyle(color: palette.ink),
          ),
          const SizedBox(height: LingferTokens.space12),
          CupertinoTextField(
            controller: _authorCtrl,
            placeholder: LingferStrings.bookAuthorPlaceholder,
            padding: const EdgeInsets.all(LingferTokens.space12),
            style: TextStyle(color: palette.ink),
          ),
          const SizedBox(height: LingferTokens.space24),
          LingferPrimaryButton(
            label: LingferStrings.saveChanges,
            onPressed: _isSaving ? null : _submit,
          ),
        ],
      ),
    );
  }
}

/// Shows book management options (Rename / Delete) (`Phase D`).
void showBookManagementMenu({
  required BuildContext context,
  required Book book,
  required VoidCallback onRename,
  required VoidCallback onDelete,
}) {
  LingferBottomSheetShell.show<void>(
    context: context,
    builder: (sheetCtx) {
      return LingferBottomSheetShell(
        title: book.title,
        maxHeightFactor: 0.42,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            LingferSecondaryButton(
              label: LingferStrings.renameBookAction,
              icon: CupertinoIcons.pencil,
              onPressed: () {
                Navigator.of(sheetCtx).pop();
                onRename();
              },
            ),
            const SizedBox(height: LingferTokens.space12),
            LingferSecondaryButton(
              label: LingferStrings.delete,
              icon: CupertinoIcons.trash,
              isDestructive: true,
              onPressed: () {
                Navigator.of(sheetCtx).pop();
                onDelete();
              },
            ),
          ],
        ),
      );
    },
  );
}
